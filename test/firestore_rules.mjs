import assert from 'node:assert/strict';

const project = process.env.REUSA_TEST_PROJECT ?? 'demo-reusa-cocha';
assert.match(project, /^demo-/);
const auth = 'http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1';
const db = `http://127.0.0.1:8080/v1/projects/${project}/databases/(default)/documents`;
const root = `projects/${project}/databases/(default)/documents`;
const suffix = Date.now();
const password = crypto.randomUUID();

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
  assert(created.localId);
  return request(auth + '/accounts:signInWithPassword?key=fake', { body: credentials });
}

const seller = await account('vendedor');
const stranger = await account('tercero');
const reviewer = await account('revision');
const id = 'ficticio-' + suffix;
const ad = 'listings/' + id;
const proof = 'revisionesPropiedad/' + id;
const role = 'roles/' + reviewer.localId;
const owner = seller.localId;
const photo = 'data:image/jpeg;base64,/9j/2Q==';
const fields = {
  propietarioUid: owner, titulo: 'Celular ficticio', categoria: 'Celulares',
  descripcion: 'Equipo de prueba', estadoEquipo: 'Bueno', precio: 175,
  imagenURL: photo, estado: 'pending', ubicacion: 'Centro',
  latitud: -17.3935, longitud: -66.1570,
};
const evidence = {
  propietarioUid: owner, comprobante: 'Factura ficticia', fotoComprobante: photo,
  serial: 'FICTICIO001', imei: '000000000000000',
};

function write(path, values, timestamps, { mask, exists } = {}) {
  return {
    update: {
      name: `${root}/${path}`,
      fields: Object.fromEntries(Object.entries(values).map(([key, value]) => {
        const type = typeof value === 'number' ? (Number.isInteger(value) ? 'integer' : 'double') : typeof value;
        return [key, { [`${type}Value`]: type === 'integer' ? String(value) : value }];
      })),
    },
    updateTransforms: timestamps.map(fieldPath => ({ fieldPath, setToServerValue: 'REQUEST_TIME' })),
    ...(mask ? { updateMask: { fieldPaths: mask } } : {}),
    ...(exists === undefined ? {} : { currentDocument: { exists } }),
  };
}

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
const createAd = (values = fields) => write(ad, values, ['creadoEn'], { exists: false });
const createProof = write(proof, evidence, ['creadoEn', 'actualizadoEn'], { exists: false });
const change = estado => write(ad, { estado }, [], { mask: ['estado'], exists: true });
const reasonChange = motivoRevision => write(proof, { motivoRevision }, ['actualizadoEn'], {
  mask: ['motivoRevision'], exists: true,
});
const status = async () => (await get(ad, seller.idToken)).fields.estado.stringValue;
const contains = results => results.some(x => x.document?.name === root + '/' + ad);

await commit(reviewer.idToken, [write(role, { role: 'superUsuario' }, [])], 403);
await commit('owner', [write(role, { role: 'superUsuario' }, [])]);
await get(role, reviewer.idToken);
await get(role, seller.idToken, 403);
await commit(reviewer.idToken, [write(role, { role: 'superUsuario' }, [])], 403);
await commit(seller.idToken, [write('roles/' + owner, { role: 'superUsuario' }, [])], 403);
await commit(seller.idToken, [createAd()], 403);
await commit(seller.idToken, [createProof], 403);
await commit(seller.idToken, [createAd({ ...fields, estado: 'approved' }), createProof], 403);
await commit(seller.idToken, [createAd({ ...fields, imei: evidence.imei }), createProof], 403);
await commit(seller.idToken, [createAd({
  ...fields, imagenURL: 'data:image/jpeg;base64,/9j/' + 'A'.repeat(204800),
}), createProof], 403);
await commit(seller.idToken, [createAd(), createProof]);
assert.equal(await status(), 'pending');
assert(contains(await ownList()));
assert(!contains(await publicList()));
await get(ad, undefined, 403);
await get(proof, seller.idToken);
await get(proof, reviewer.idToken);
await get(proof, stranger.idToken, 403);
await get(proof, undefined, 403);
await commit(seller.idToken, [change('approved')], 403);
await commit(stranger.idToken, [change('approved')], 403);
await commit(reviewer.idToken, [reasonChange('Motivo sin cambiar el estado')], 403);
await commit(reviewer.idToken, [change('correctionRequested')], 403);
await commit(reviewer.idToken, [change('correctionRequested'), reasonChange('   ')], 403);
const reason = 'Aclara la evidencia de propiedad';
await commit(reviewer.idToken, [change('correctionRequested'), reasonChange(reason)]);
assert.equal(await status(), 'correctionRequested');
assert.equal((await get(proof, seller.idToken)).fields.motivoRevision.stringValue, reason);
assert.equal((await get(ad, seller.idToken)).fields.motivoRevision, undefined);
const editedAd = write(ad, { estado: 'pending', titulo: 'Celular corregido' }, [], {
  mask: ['estado', 'titulo'], exists: true,
});
const editedProof = write(proof, { comprobante: 'Factura ficticia corregida' }, ['actualizadoEn'], {
  mask: ['comprobante', 'motivoRevision'], exists: true,
});
await commit(seller.idToken, [editedAd], 403);
await commit(seller.idToken, [editedProof], 403);
await commit(stranger.idToken, [editedAd, editedProof], 403);
await commit(seller.idToken, [editedAd, editedProof]);
assert.equal(await status(), 'pending');
assert.equal((await get(proof, reviewer.idToken)).fields.motivoRevision, undefined);
await commit(reviewer.idToken, [change('rejected')], 403);
if (process.argv.includes('--reject')) {
  await commit(reviewer.idToken, [change('rejected'), reasonChange('Prueba de rechazo')]);
  assert.equal(await status(), 'rejected');
  await commit(seller.idToken, [editedAd, editedProof], 403);
  await get(ad, undefined, 403);
} else {
  await commit(reviewer.idToken, [change('approved')]);
  assert.equal(await status(), 'approved');
  assert(contains(await publicList()));
  await get(ad);
  await get(proof, stranger.idToken, 403);

  const purchase = 'solicitudesCompra/' + id;
  const report = 'reportes/' + id;
  await commit(stranger.idToken, [write(purchase, {
    listingId: id, compradorUid: stranger.localId, vendedorUid: owner,
    mensaje: 'Compra ficticia', estado: 'pending',
  }, ['creadoEn'])]);
  await commit(seller.idToken, [write(purchase, { estado: 'accepted' }, [], { mask: ['estado'] })]);
  await commit(stranger.idToken, [write(report, {
    listingId: id, reportanteUid: stranger.localId, motivo: 'Reporte ficticio', estado: 'pending',
  }, ['creadoEn'])]);
  await get(report, stranger.idToken, 403);
  await get(report, reviewer.idToken);
  await commit(reviewer.idToken, [
    write(report, { estado: 'resolved' }, [], { mask: ['estado'] }),
    change('removed'),
  ]);
  assert.equal(await status(), 'removed');
  await get(ad, undefined, 403);
}
console.log('Ciclo de revision, privacidad y permisos verificados. Estado final: ' + await status());
