import assert from 'node:assert/strict';

const project = process.env.REUSA_TEST_PROJECT ?? 'demo-reusa-cocha';
assert.match(project, /^demo-/);
const auth = 'http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1';
const db = `http://127.0.0.1:8080/v1/projects/${project}/databases/(default)/documents`;
const root = `projects/${project}/databases/(default)/documents`;
const suffix = Date.now();
const password = 'Ficticia-12345';

async function request(url, { token, body, expected = 200 } = {}) {
  const res = await fetch(url, {
    method: body ? 'POST' : 'GET',
    headers: {
      'Content-Type': 'application/json',
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
    },
    body: body ? JSON.stringify(body) : undefined,
  });
  const data = await res.json();
  assert.equal(res.status, expected, `${url}: ${JSON.stringify(data).slice(0, 500)}`);
  return data;
}

async function account(role) {
  const email = `${role}-${suffix}@example.test`;
  const credentials = { email, password, returnSecureToken: true };
  const created = await request(`${auth}/accounts:signUp?key=fake`, { body: credentials });
  const claims = {
    superusuario: { role: 'superusuario' },
    legado: { moderator: true },
    usuario: { role: 'usuario', moderator: true },
    degradado: { role: 'superusuario' },
  }[role];
  if (!claims) return created;
  await request(`${auth}/projects/${project}/accounts:update`, {
    token: 'owner',
    body: { localId: created.localId, customAttributes: JSON.stringify(claims) },
  });
  return request(`${auth}/accounts:signInWithPassword?key=fake`, { body: credentials });
}

const seller = await account('vendedor');
const buyer = await account('comprador');
const stranger = await account('usuario');
const moderator = await account('superusuario');
const legacyAdmin = await account('legado');
const documentAdmin = await account('rol-documento');
const revokedAdmin = await account('degradado');
// Fixture JPEG mínima para comprobar el formato de Rules. Flutter comprueba el códec.
const photo = 'data:image/jpeg;base64,/9j/2Q==';
const id = `ficticio-${suffix}`;
const ad = `listings/${id}`;
const proof = `revisionesPropiedad/${id}`;
const owner = seller.localId;
const fields = {
  id, propietarioUid: owner, titulo: 'Taladro ficticio', categoria: 'Herramientas',
  marca: 'Marca ficticia', modelo: 'A1', descripcion: 'Equipo de prueba',
  condicion: 'Bueno', precioCentavos: 17550, imagenURL: photo, estado: 'pending', version: 1,
};
const evidence = {
  propietarioUid: owner, comprobante: photo, declaracionPropiedad: true,
  serial: 'FICTICIO001', imei: '000000000000000',
};

function write(path, values, timestamps, { mask, exists } = {}) {
  return {
    update: {
      name: `${root}/${path}`,
      fields: Object.fromEntries(Object.entries(values).map(([key, value]) => {
        if (Array.isArray(value)) {
          return [key, { arrayValue: { values: value.map(item => ({ stringValue: item })) } }];
        }
        const type = typeof value === 'number'
          ? (Number.isInteger(value) ? 'integer' : 'double')
          : typeof value;
        return [key, { [`${type}Value`]: type === 'integer' ? String(value) : value }];
      })),
    },
    updateTransforms: timestamps.map(fieldPath => ({ fieldPath, setToServerValue: 'REQUEST_TIME' })),
    ...(mask ? { updateMask: { fieldPaths: mask } } : {}),
    ...(exists === undefined ? {} : { currentDocument: { exists } }),
  };
}

const del = path => ({ delete: `${root}/${path}` });

const commit = (token, writes, expected) => request(`${db}:commit`, {
  token, body: { writes }, expected,
});
const get = (path, token, expected) => request(`${db}/${path}`, { token, expected });
const publicList = () => request(`${db}:runQuery`, {
  body: {
    structuredQuery: {
      from: [{ collectionId: 'listings' }],
      where: { fieldFilter: {
        field: { fieldPath: 'estado' }, op: 'EQUAL', value: { stringValue: 'approved' },
      } },
    },
  },
});
const ownList = () => request(`${db}:runQuery`, {
  token: seller.idToken,
  body: {
    structuredQuery: {
      from: [{ collectionId: 'listings' }],
      where: { fieldFilter: {
        field: { fieldPath: 'propietarioUid' }, op: 'EQUAL', value: { stringValue: owner },
      } },
    },
  },
});
const createAd = (values = fields) => write(ad, values, ['creadoEn', 'actualizadoEn'], { exists: false });
const putProof = write(proof, evidence, ['actualizadoEn']);
const decision = (estado, motivoRevision, path = ad, actor = moderator) => write(
  path, { estado, revisadoPor: actor.localId, ...(motivoRevision ? { motivoRevision } : {}) },
  ['actualizadoEn', 'revisadoEn'], { mask: ['estado', 'motivoRevision', 'revisadoPor'], exists: true },
);
const status = async () => (await get(ad, seller.idToken)).fields.estado.stringValue;
const profile = account => `usuarios/${account.localId}`;
const terms = (account, overrides = {}) => write(profile(account), {
  email: account.email,
  nombres: 'Cuenta',
  apellidos: 'De prueba',
  telefono: '70000001',
  zona: 'Cochabamba',
  departamento: 'Cochabamba',
  versionTerminos: 1,
  ...overrides,
}, ['aceptoTerminosEn'], { exists: false });
const role = account => `roles/${account.localId}`;
const roleDoc = (account, assignedRole) => write(role(account), { role: assignedRole }, []);

await commit(documentAdmin.idToken, [roleDoc(documentAdmin, 'superUsuario')], 403);
await commit('owner', [
  roleDoc(documentAdmin, 'superUsuario'),
  roleDoc(revokedAdmin, 'usuario'),
]);
assert.equal((await get(role(documentAdmin), documentAdmin.idToken)).fields.role.stringValue,
  'superUsuario');
await get(role(documentAdmin), stranger.idToken, 403);
await get(role(documentAdmin), undefined, 403);
await request(`${db}:runQuery`, {
  token: documentAdmin.idToken,
  body: { structuredQuery: { from: [{ collectionId: 'roles' }] } },
  expected: 403,
});

await commit(seller.idToken, [createAd(), putProof], 403);
await commit(seller.idToken, [terms(seller, { versionTerminos: 0 })], 403);
await commit(seller.idToken, [terms(seller, { role: 'superusuario' })], 403);
await commit(seller.idToken, [terms(seller, { suspendido: false })], 403);
await commit(seller.idToken, [terms(moderator)], 403);
await commit(seller.idToken, [terms(seller)]);
await commit(stranger.idToken, [terms(stranger)]);
await commit(legacyAdmin.idToken, [terms(legacyAdmin)]);
await commit(revokedAdmin.idToken, [terms(revokedAdmin)]);
await get(profile(seller), seller.idToken);
await get(profile(seller), stranger.idToken, 403);
await commit(seller.idToken, [createAd()], 403);
await commit(seller.idToken, [putProof], 403);
await commit(seller.idToken, [createAd({ ...fields, estado: 'approved' }), putProof], 403);
await commit(seller.idToken, [createAd({ ...fields, imei: evidence.imei }), putProof], 403);
await commit(seller.idToken, [createAd({ ...fields, imagenURL: `data:image/jpeg;base64,/9j/${'A'.repeat(204800)}` }), putProof], 403);
await commit(seller.idToken, [createAd(), putProof]);
assert.equal(await status(), 'pending');
assert((await ownList()).some(x => x.document?.name === `${root}/${ad}`));
assert(!(await publicList()).some(x => x.document?.name === `${root}/${ad}`));
await get(ad, undefined, 403);
await get(proof, seller.idToken);
await get(proof, moderator.idToken, 403);
await get(proof, documentAdmin.idToken, 403);
await commit(moderator.idToken, [decision('approved')], 403);
await commit(moderator.idToken, [terms(moderator)]);
await commit(documentAdmin.idToken, [terms(documentAdmin)]);
await get(proof, moderator.idToken);
await get(proof, legacyAdmin.idToken);
await get(proof, documentAdmin.idToken);
await get(proof, revokedAdmin.idToken, 403);
await commit(documentAdmin.idToken, [roleDoc(revokedAdmin, 'superUsuario')], 403);
await get(proof, stranger.idToken, 403);
await get(proof, undefined, 403);
await commit(seller.idToken, [decision('approved')], 403);
const moderatorOwnId = `${id}-moderador`;
const moderatorOwnAd = `listings/${moderatorOwnId}`;
await commit(moderator.idToken, [
  write(moderatorOwnAd, {
    ...fields, id: moderatorOwnId, propietarioUid: moderator.localId,
  }, ['creadoEn', 'actualizadoEn'], { exists: false }),
  write(`revisionesPropiedad/${moderatorOwnId}`, {
    ...evidence, propietarioUid: moderator.localId,
  }, ['actualizadoEn'], { exists: false }),
], 403);
await commit('owner', [
  write(moderatorOwnAd, {
    ...fields, id: moderatorOwnId, propietarioUid: moderator.localId,
  }, ['creadoEn', 'actualizadoEn']),
  write(`revisionesPropiedad/${moderatorOwnId}`, {
    ...evidence, propietarioUid: moderator.localId,
  }, ['actualizadoEn']),
]);
await commit(moderator.idToken, [decision('approved', null, moderatorOwnAd)], 403);
await commit(stranger.idToken, [decision('rejected', 'Motivo ficticio', ad, stranger)], 403);
await commit(moderator.idToken, [decision('correctionsRequested')], 403);
await commit(moderator.idToken, [decision('correctionsRequested', 'Mejora la foto del comprobante')]);
assert.equal(await status(), 'correctionsRequested');
assert.equal((await get(ad, seller.idToken)).fields.motivoRevision.stringValue,
  'Mejora la foto del comprobante');
const { id: unusedId, propietarioUid: unusedOwner, ...changes } = fields;
const resubmit = write(ad, { ...changes, version: 2 }, ['actualizadoEn'], {
  mask: [...Object.keys(changes), 'motivoRevision', 'revisadoEn', 'revisadoPor'], exists: true,
});
await commit(seller.idToken, [resubmit], 403);
await commit(seller.idToken, [putProof], 403);
await commit(seller.idToken, [resubmit, putProof]);
assert.equal(await status(), 'pending');
if (process.argv.includes('--reject')) {
  await commit(moderator.idToken, [decision('rejected', 'Motivo ficticio')]);
  assert.equal(await status(), 'rejected');
  await commit(seller.idToken, [resubmit, putProof], 403);
  await get(ad, undefined, 403);
} else {
  await commit(moderator.idToken, [decision('approved')]);
  assert.equal(await status(), 'approved');
  assert((await publicList()).some(x => x.document?.name === `${root}/${ad}`));
  await get(ad);
  await get(proof, stranger.idToken, 403);
  await commit(seller.idToken, [resubmit, putProof], 403);

  const reportPath = `reportes/${id}_${buyer.localId}`;
  const report = (overrides = {}) => write(reportPath, {
    anuncioId: id, propietarioUid: owner, reportanteUid: buyer.localId,
    motivo: 'Información engañosa', detalle: 'Texto de prueba',
    evidencia: 'data:image/jpeg;base64,/9j/', estado: 'pending', ...overrides,
  }, ['creadoEn']);
  const purchasePath = `solicitudesCompra/${id}_${buyer.localId}`;
  const purchase = (overrides = {}) => write(purchasePath, {
    anuncioId: id, compradorUid: buyer.localId, vendedorUid: owner,
    titulo: fields.titulo, precioCentavos: fields.precioCentavos, versionAnuncio: 2,
    mensaje: '', estado: 'pending', ...overrides,
  }, ['creadoEn'], { exists: false });
  await commit(buyer.idToken, [report()], 403);
  await commit(buyer.idToken, [purchase()], 403);
  await commit(buyer.idToken, [terms(buyer)]);
  await commit(buyer.idToken, [report({ motivo: 'Otro', detalle: '' })], 403);
  await commit(buyer.idToken, [report({ propietarioUid: stranger.localId })], 403);
  await commit(buyer.idToken, [report()]);
  await commit(buyer.idToken, [report()], 403);
  await get(reportPath, buyer.idToken);
  await get(reportPath, seller.idToken, 403);
  await get(reportPath, moderator.idToken);
  const resolve = write(reportPath, {
    estado: 'resolved', resolucion: 'Se revisó el anuncio.', resueltoPor: moderator.localId,
  }, ['resueltoEn'], { mask: ['estado', 'resolucion', 'resueltoPor'], exists: true });
  await commit(buyer.idToken, [resolve], 403);
  await commit(moderator.idToken, [resolve]);

  const suspend = account => write(profile(account), {
    suspendido: true, motivoSuspension: 'Incumplimiento ficticio',
  }, ['suspendidoEn', 'actualizadoEn'], { mask: ['suspendido', 'motivoSuspension'], exists: true });
  const restore = write(profile(seller), { suspendido: false }, ['actualizadoEn'], {
    mask: ['suspendido', 'motivoSuspension', 'suspendidoEn'], exists: true,
  });
  await commit(seller.idToken, [suspend(buyer)], 403);
  await commit(moderator.idToken, [suspend(moderator)], 403);
  await commit(moderator.idToken, [suspend(seller)]);
  await commit(seller.idToken, [restore], 403);
  await commit(buyer.idToken, [purchase()], 403);
  await commit(moderator.idToken, [restore]);

  await commit(buyer.idToken, [purchase({ precioCentavos: 1 })], 403);
  await commit(buyer.idToken, [purchase({ versionAnuncio: 1 })], 403);
  await commit(buyer.idToken, [purchase()]);
  await get(purchasePath, seller.idToken);
  await get(purchasePath, buyer.idToken);
  await get(purchasePath, stranger.idToken, 403);
  const purchaseDecision = estado => write(purchasePath, { estado }, ['actualizadoEn'], {
    mask: ['estado'], exists: true,
  });
  const acceptWithReply = respuestaVendedor => write(purchasePath, {
    estado: 'accepted', respuestaVendedor,
  }, ['actualizadoEn'], { mask: ['estado', 'respuestaVendedor'], exists: true });
  const reserve = write(ad, { estado: 'reserved', solicitudAceptadaId: `${id}_${buyer.localId}` },
    ['actualizadoEn'], { mask: ['estado', 'solicitudAceptadaId'], exists: true });
  const sell = write(ad, { estado: 'sold' }, ['actualizadoEn'], { mask: ['estado'], exists: true });
  await commit(seller.idToken, [purchaseDecision('accepted')], 403);
  await commit(seller.idToken, [reserve], 403);
  await commit(buyer.idToken, [reserve, purchaseDecision('accepted')], 403);
  await commit(moderator.idToken, [suspend(buyer)]);
  await commit(seller.idToken, [reserve, purchaseDecision('accepted')], 403);
  const restoreBuyer = write(profile(buyer), { suspendido: false }, ['actualizadoEn'], {
    mask: ['suspendido', 'motivoSuspension', 'suspendidoEn'], exists: true,
  });
  await commit(moderator.idToken, [restoreBuyer]);
  await commit(seller.idToken, [reserve, acceptWithReply('   ')], 403);
  await commit(seller.idToken, [reserve, acceptWithReply('a'.repeat(501))], 403);
  await commit(seller.idToken, [reserve, acceptWithReply('Mensaje para coordinar la entrega.')]);
  assert.equal((await get(purchasePath, buyer.idToken)).fields.respuestaVendedor.stringValue,
    'Mensaje para coordinar la entrega.');
  assert.equal(await status(), 'reserved');
  await get(ad, undefined, 403);
  await commit(seller.idToken, [sell], 403);
  await commit(seller.idToken, [sell, purchaseDecision('sold')]);
  assert.equal(await status(), 'sold');
  assert.equal((await get(purchasePath, buyer.idToken)).fields.estado.stringValue, 'sold');

  const secondId = `${id}-retirar`;
  const secondAd = `listings/${secondId}`;
  const secondProof = `revisionesPropiedad/${secondId}`;
  const secondLocation = { ubicacion: 'Cala Cala', latitud: -17.36, longitud: -66.16 };
  const createSecond = (location = secondLocation) => write(
    secondAd, { ...fields, id: secondId, ...location }, ['creadoEn', 'actualizadoEn'], { exists: false },
  );
  const evidenceSecond = write(secondProof, evidence, ['actualizadoEn']);
  await commit(seller.idToken, [createSecond({ ubicacion: 'Centro' }), evidenceSecond], 403);
  await commit(seller.idToken, [createSecond({ ...secondLocation, latitud: 91 }), evidenceSecond], 403);
  await commit(seller.idToken, [createSecond(), evidenceSecond]);
  await commit(legacyAdmin.idToken, [decision('approved', null, secondAd, legacyAdmin)]);
  await get(secondAd);
  await commit(moderator.idToken, [decision('removed', 'Retiro de prueba', secondAd)]);
  await get(secondAd, undefined, 403);
  assert.equal((await get(secondAd, seller.idToken)).fields.estado.stringValue, 'removed');

  const thirdId = `${id}-reserva`;
  const thirdAd = `listings/${thirdId}`;
  const thirdProof = `revisionesPropiedad/${thirdId}`;
  const thirdPurchaseId = `${thirdId}_${buyer.localId}`;
  const thirdPurchase = `solicitudesCompra/${thirdPurchaseId}`;
  await commit(seller.idToken, [
    write(thirdAd, { ...fields, id: thirdId }, ['creadoEn', 'actualizadoEn'], { exists: false }),
    write(thirdProof, evidence, ['actualizadoEn']),
  ]);
  await commit(moderator.idToken, [decision('approved', null, thirdAd)]);
  const edited = write(thirdAd, { ...changes, version: 2 }, ['actualizadoEn'], {
    mask: [...Object.keys(changes), 'motivoRevision', 'revisadoEn', 'revisadoPor'], exists: true,
  });
  await commit(seller.idToken, [edited, write(thirdProof, evidence, ['actualizadoEn'])]);
  await get(thirdAd, undefined, 403);
  await commit(moderator.idToken, [decision('approved', null, thirdAd)]);
  await commit(buyer.idToken, [write(thirdPurchase, {
    anuncioId: thirdId, compradorUid: buyer.localId, vendedorUid: owner,
    titulo: fields.titulo, precioCentavos: fields.precioCentavos, versionAnuncio: 2,
    mensaje: '', estado: 'pending',
  }, ['creadoEn'], { exists: false })]);
  await commit(seller.idToken, [
    write(thirdAd, { estado: 'reserved', solicitudAceptadaId: thirdPurchaseId },
      ['actualizadoEn'], { mask: ['estado', 'solicitudAceptadaId'], exists: true }),
    write(thirdPurchase, { estado: 'accepted' }, ['actualizadoEn'], { mask: ['estado'], exists: true }),
  ]);
  const removeReserved = decision('removed', 'Infracción detectada', thirdAd);
  const cancelReserved = write(thirdPurchase, { estado: 'cancelled' }, ['actualizadoEn'], {
    mask: ['estado'], exists: true,
  });
  await commit(moderator.idToken, [removeReserved], 403);
  await commit(moderator.idToken, [cancelReserved], 403);
  await commit(moderator.idToken, [removeReserved, cancelReserved]);
  assert.equal((await get(thirdPurchase, buyer.idToken)).fields.estado.stringValue, 'cancelled');
  assert.equal((await get(thirdAd, seller.idToken)).fields.estado.stringValue, 'removed');

  const oldId = `${id}-legacy`;
  const oldAd = `listings/${oldId}`;
  const oldProof = `revisionesPropiedad/${oldId}`;
  const oldReport = `reportes/${oldId}-reporte-previo`;
  const oldPurchaseId = `${oldId}-solicitud-previa`;
  const oldPurchase = `solicitudesCompra/${oldPurchaseId}`;
  const previousListing = {
    titulo: 'Taladro anterior', descripcion: 'Equipo registrado antes del cambio',
    imagenURL: photo, propietarioUid: owner, estado: 'pending',
    categoria: 'Herramientas', precio: 180, estadoEquipo: 'Bueno', ...secondLocation,
  };
  await commit('owner', [
    write(oldAd, previousListing, ['creadoEn']),
    write(oldProof, { propietarioUid: owner, comprobante: 'Comprobante histórico' }, ['creadoEn']),
    write(oldReport, { listingId: oldId, reportanteUid: buyer.localId, motivo: 'Reporte previo', estado: 'pending' }, ['creadoEn']),
    write(oldPurchase, {
      listingId: oldId, compradorUid: buyer.localId, vendedorUid: owner, mensaje: 'Solicitud previa', estado: 'accepted',
    }, ['creadoEn']),
  ]);
  await commit(documentAdmin.idToken, [decision('approved', null, oldAd, documentAdmin)]);
  assert.equal((await get(oldAd)).fields.precio.integerValue, '180');
  await get(oldReport, buyer.idToken);
  await get(oldReport, stranger.idToken, 403);
  await commit(documentAdmin.idToken, [write(oldReport, {
    estado: 'resolved', resolucion: 'Se revisó el reporte anterior.',
    resueltoPor: documentAdmin.localId,
  }, ['resueltoEn'], { mask: ['estado', 'resolucion', 'resueltoPor'], exists: true })]);
  assert.equal((await get(oldReport, buyer.idToken)).fields.listingId.stringValue, oldId);

  const modernPurchase = (price) => write(`solicitudesCompra/${oldId}_${stranger.localId}`, {
    anuncioId: oldId, compradorUid: stranger.localId, vendedorUid: owner,
    titulo: previousListing.titulo, precioCentavos: price, versionAnuncio: 0,
    mensaje: '', estado: 'pending',
  }, ['creadoEn'], { exists: false });
  await commit(stranger.idToken, [modernPurchase(180)], 403);
  await commit(stranger.idToken, [modernPurchase(18000)]);
  const acceptOld = write(oldPurchase, { estado: 'accepted' }, ['actualizadoEn'], {
    mask: ['estado'], exists: true,
  });
  const reserveOld = write(oldAd, { estado: 'reserved', solicitudAceptadaId: oldPurchaseId },
    ['actualizadoEn'], { mask: ['estado', 'solicitudAceptadaId'], exists: true });
  await commit(seller.idToken, [acceptOld], 403);
  await commit(seller.idToken, [reserveOld], 403);
  await commit(buyer.idToken, [reserveOld, acceptOld], 403);
  await commit(seller.idToken, [reserveOld, acceptOld]);
  assert.equal((await get(oldAd, seller.idToken)).fields.estado.stringValue, 'reserved');
  await commit(seller.idToken, [
    write(oldAd, { estado: 'sold' }, ['actualizadoEn'], { mask: ['estado'], exists: true }),
    write(oldPurchase, { estado: 'sold' }, ['actualizadoEn'], { mask: ['estado'], exists: true }),
  ]);
  assert.equal((await get(oldPurchase, buyer.idToken)).fields.estado.stringValue, 'sold');

  const oldRemovalId = `${oldId}-retiro`;
  const oldRemovalAd = `listings/${oldRemovalId}`;
  const oldRemovalPurchaseId = `${oldRemovalId}-solicitud-previa`;
  const oldRemovalPurchase = `solicitudesCompra/${oldRemovalPurchaseId}`;
  await commit('owner', [
    write(oldRemovalAd, { ...previousListing, estado: 'approved' }, ['creadoEn']),
    write(oldRemovalPurchase, {
      listingId: oldRemovalId, compradorUid: buyer.localId, vendedorUid: owner,
      mensaje: 'Pendiente anterior', estado: 'pending',
    }, ['creadoEn']),
  ]);
  await commit(seller.idToken, [
    write(oldRemovalAd, { estado: 'reserved', solicitudAceptadaId: oldRemovalPurchaseId },
      ['actualizadoEn'], { mask: ['estado', 'solicitudAceptadaId'], exists: true }),
    write(oldRemovalPurchase, { estado: 'accepted' }, ['actualizadoEn'], { mask: ['estado'], exists: true }),
  ]);
  await commit(documentAdmin.idToken, [
    decision('removed', 'Retiro de una reserva anterior', oldRemovalAd, documentAdmin),
    write(oldRemovalPurchase, { estado: 'cancelled' }, ['actualizadoEn'], { mask: ['estado'], exists: true }),
  ]);
  assert.equal((await get(oldRemovalAd, seller.idToken)).fields.estado.stringValue, 'removed');
  assert.equal((await get(oldRemovalPurchase, buyer.idToken)).fields.estado.stringValue, 'cancelled');

  // Pruebas de chat atómico, reporte de conversación, pausa/eliminación, SuperAdmin y recuperación verificada.
  const chatListingId = `${id}-chat`;
  const chatAd = `listings/${chatListingId}`;
  const chatProof = `revisionesPropiedad/${chatListingId}`;
  const convId = `${chatListingId}_${buyer.localId}`;
  const convPath = `conversaciones/${convId}`;
  const msgPath1 = `${convPath}/mensajes/msg1`;
  const msgPath2 = `${convPath}/mensajes/msg2`;
  await commit(seller.idToken, [
    write(chatAd, { ...fields, id: chatListingId }, ['creadoEn', 'actualizadoEn'], { exists: false }),
    write(chatProof, evidence, ['actualizadoEn']),
  ]);
  await commit(moderator.idToken, [decision('approved', null, chatAd)]);
  // Comprador debe poder consultar la conversación aún inexistente (404, nunca 403) y enviar el 1er mensaje en transacción.
  await get(convPath, buyer.idToken, 404);
  await get(convPath, stranger.idToken, 403);
  await commit(buyer.idToken, [
    write(convPath, {
      anuncioId: chatListingId, compradorUid: buyer.localId, vendedorUid: owner,
      participantes: [buyer.localId, owner], tituloAnuncio: fields.titulo,
    }, ['creadoEn'], { exists: false }),
    write(msgPath1, { emisorUid: buyer.localId, texto: 'Hola, ¿sigue disponible?' }, ['creadoEn'], { exists: false }),
  ]);
  await commit(seller.idToken, [
    write(convPath, { ultimoMensaje: 'Sí, está disponible' }, ['actualizadoEn'], { mask: ['ultimoMensaje'], exists: true }),
    write(msgPath2, { emisorUid: owner, texto: 'Sí, está disponible' }, ['creadoEn'], { exists: false }),
  ]);
  await commit(stranger.idToken, [
    write(`${convPath}/mensajes/msg3`, { emisorUid: stranger.localId, texto: 'Intruso' }, ['creadoEn'], { exists: false }),
  ], 403);
  const convReportPath = `reportes/conv_${convId}_${buyer.localId}`;
  await commit(buyer.idToken, [write(convReportPath, {
    anuncioId: chatListingId, conversacionId: convId, reportanteUid: buyer.localId,
    propietarioUid: owner, reportadoUid: owner, motivo: 'Acoso o conducta indebida',
    detalle: 'Prueba de reporte desde conversación', evidencia: photo, estado: 'pending',
  }, ['creadoEn'], { exists: false })]);
  await get(convPath, moderator.idToken);
  await get(msgPath1, moderator.idToken);
  // SuperAdmin sugiere correcciones sobre un anuncio ya aprobado y puede rechazarlo.
  await commit(moderator.idToken, [decision('correctionsRequested', 'Mejora la descripción', chatAd)]);
  assert.equal((await get(chatAd, seller.idToken)).fields.estado.stringValue, 'correctionsRequested');
  await commit(moderator.idToken, [decision('rejected', 'Según Términos y condiciones (5. Revisión)', chatAd)]);
  assert.equal((await get(chatAd, seller.idToken)).fields.estado.stringValue, 'rejected');
  // El vendedor puede eliminar su anuncio y su comprobante juntos.
  await commit(seller.idToken, [del(chatAd), del(chatProof)]);
  await get(chatAd, seller.idToken, 403);
  assert(!(await ownList()).some(x => x.document?.name === `${root}/${chatAd}`));

  // Recuperación de contraseña con verificación de nombre completo, CI, celular y fecha de nacimiento.
  await commit(seller.idToken, [
    write(`datosPrivados/${owner}`, {
      ci: '9876543-CB', fechaNacimiento: '1999-05-14', direccion: 'Av. América 123',
    }, [], { exists: false }),
  ]);
  const recId = 'rec00000000000000001';
  const recPath = `solicitudesRecuperacion/${recId}`;
  await commit(undefined, [write(recPath, { email: seller.email, estado: 'pending' }, ['creadoEn'], { exists: false })]);
  await commit(moderator.idToken, [write(recPath, {
    estado: 'approved', usuarioUid: owner, revisadoPor: moderator.localId,
  }, ['actualizadoEn'], { mask: ['estado', 'usuarioUid', 'revisadoPor'], exists: true })]);
  await commit(undefined, [write(recPath, {
    estado: 'verified', nombreVerificado: 'cuenta de prueba',
    telefonoVerificado: '70000001', ciVerificado: 'CI-INCORRECTO', fechaNacimientoVerificada: '1999-05-14',
  }, ['verificadoEn'], { mask: ['estado', 'nombreVerificado', 'telefonoVerificado', 'ciVerificado', 'fechaNacimientoVerificada'], exists: true })], 403);
  await commit(undefined, [write(recPath, {
    estado: 'verified', nombreVerificado: '  Cuenta   De   Prueba ',
    telefonoVerificado: '7000-0001', ciVerificado: '9876543-CB', fechaNacimientoVerificada: '1999-05-14',
  }, ['verificadoEn'], { mask: ['estado', 'nombreVerificado', 'telefonoVerificado', 'ciVerificado', 'fechaNacimientoVerificada'], exists: true })]);
  assert.equal((await get(recPath)).fields.estado.stringValue, 'verified');
}
console.log(`Reglas verificadas hasta ${await status()} con cuentas ficticias.`);
