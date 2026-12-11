// These endpoints and identities are reserved for the local Firebase Emulator.
const project = 'demo-reusa-cocha';
const authUrl = 'http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1';
const documents = `projects/${project}/databases/(default)/documents`;
const firestoreUrl = `http://127.0.0.1:8080/v1/${documents}`;
const password = 'ReusaDemo12345';
const termsVersion = 1;

const demoPhoto = jpeg(`
/9j/4AAQSkZJRgABAQEAYABgAAD/2wBDAAMCAgMCAgMDAwMEAwMEBQgFBQQEBQoHBwYIDAoMDAsKCwsNDhIQDQ4RDgsLEBYQERMU
FRUVDA8XGBYUGBIUFRT/2wBDAQMEBAUEBQkFBQkUDQsNFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQU
FBQUFBQUFBT/wAARCAB4APADASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUF
BAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVW
V1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi
4+Tl5ufo6erx8vP09fb3+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgECBAQDBAcFBAQAAQJ3AAEC
AxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAVYnLRChYkNOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVm
Z2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk5ebn6Onq
8vP09fb3+Pn6/9oADAMBAAIRAxEAPwD4nooor1T4QKKKKACiiigAooooAKKK2PCPh7/hKvENppf2j7L5+/8Ae7N+3ajN0yM/dx1o
InONOLnLZamPRXsH/DPn/Uf/APJP/wC2Uf8ADPn/AFH/APyT/wDtlK6PK/tfBf8APz8H/keP0V7B/wAM+f8AUf8A/JP/AO2Uf8M+
f9R//wAk/wD7ZRdB/a+C/wCfn4P/ACPH6K9g/wCGfP8AqP8A/kn/APbKP+GfP+o//wCSf/2yi6D+18F/z8/B/wCR4/RXsH/DPn/U
f/8AJP8A+2Uf8M+f9R//AMk//tlF0H9r4L/n5+D/AMjx+ivYP+GfP+o//wCSf/2yj/hnz/qP/wDkn/8AbKLoP7XwX/Pz8H/keP0V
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
UUUUAf/Z
`);
const demoProof = jpeg(`
/9j/4AAQSkZJRgABAQEAYABgAAD/2wBDAAMCAgMCAgMDAwMEAwMEBQgFBQQEBQoHBwYIDAoMDAsKCwsNDhIQDQ4RDgsLEBYQERMU
FRUVDA8XGBYUGBIUFRT/2wBDAQMEBAUEBQkFBQkUDQsNFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQU
FBQUFBQUFBT/wAARCAB4APADASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUF
BAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVW
V1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi
4+Tl5ufo6erx8vP09fb3+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgECBAQDBAcFBAQAAQJ3AAEC
AxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAVYnLRChYkNOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVm
Z2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk5ebn6Onq
8vP09fb3+Pn6/9oADAMBAAIRAxEAPwD9IKKKKDzAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACi
iigAooooAKKKKACuF+OHibUvB/wu1rV9Iufsmo2/keVN5avt3TxqeGBB4Yjkd67qqup6XZa1YyWWoWkF/Zy4329zEskb4IIyrAg4
IB+oFNaMwxEJVaM6cHZtNJ9m1v8AI+H/APhpb4kf9DH/AOSNt/8AG6P+GlviR/0Mf/kjbf8AxuvsP/hV3gz/AKFHQv8AwWw//E0f
8Ku8Gf8AQo6F/wCC2H/4mtuePY+L/sTNP+gx/fL/ADPjz/hpb4kf9DH/AOSNt/8AG6P+GlviR/0Mf/kjbf8AxuvsP/hV3gz/AKFH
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
Z9HUV89Xf7TvitPgl4D8Y6f8ItX13xN4vhFzb+H9NvN1rYwsN6SXeoPEkcCmNozl1HzMVGQpauW+Hv7YB+PPw0+NGn/2DP4I8a+D
NKuhdwWerRahFG5hn2PBdwYVmVojnAG04wTzgHys+rqK/Nf4a/GvWv8AhR/7H934h8Q+NtV1jxJ4vubKe9svFD232nGrGNVvg8Ur
XcIUqvlFk+UFdwB4+jPE/wC2dqK/FnxR4Q8B/CzWviLp/g5R/wAJPq+nX0Fv9ibBJjgikx9ocbWGwOrEowAOM0DcGj6cor8+/wBk
D9q28+Hn7Fg8aeOtR1/x5r954pl0bS7Se8e7vr+5kWPybdHlYkD77deAGwCcA/Qnwm/ai1fxb8RLr4deO/hze/Df4gDSzrNjpU+p
wahb31sGK5juIgFDBgcqRxg88GgTg0fQFFfEnjX9vr4nfDPx54T8IeLP2eDpWueJp1i0+zt/GttezSAyKhbZBA5Ay3G7aDtbB+Vs
fbdAnFrcKKKKCQooooAKKKKACiiigAooooAKKKKACiiigAooooA8++P2m+PdV+EXiOH4Y6tHo3jpYVl0y4mhhlR3R1Zoisysn7xA
6AsMAsDkYr8yviZ4Y+Ivx50WHwrF+yFJ4R+JzSwGbx7YQvp1v5ySKZJsiFIfnweWlfG4kZIGP12ooNIy5T4y8YfDnxlH+3n+ztrF
1puqa5YaL4Xu7PV/EkNlK9mtz9ju0JkmC7ULuwwGIJLj1FcD+z18MPGWi/sI/tEaBqPhLXbDXtU1XXJLDS7rTZo7q7WSyt1jaKJl
DSBmVgCoOSCB0r9C6KA52eWfssaNf+Hv2bfhlpmq2NzpmpWnh6ygubO8haKaGRYVDI6MAVYHggjIr48/bC/Zp8ceKP2nIdN8J6Xq
E3gL4rjTIfF13ZW0jxWbWU6FpZHAKRHylRl3febfgE81+i1FAlJp3PjH9vD4f61qWu/B+ZfBOv8Aj34S6LdzDxD4T8LI8s8w2xi2
PkIVMiptbAzgYIJUNmvOf2cvhn4l8O+Kf2o93wq1n4f6X4k8PCTw/pH9nkxNEIJ1SFHiBjMxEkZMSsWDMw5Kk1+ilFA1Oysfl74U
+D/jy3+Dn7FVlL4J8RxXnh/xtcXesW76TOJNNhOriQS3ClMwoU+bc+Bt56V6z4KTx/8AsoftBfGm2tPhZ4n+IGnfEHVW17QdU0GJ
HtUuHMsjQ3crMq26B5tu5jnCZAYEGvumigHO5+UHhH9lr4geKf2A9H0ufwJqk2veHvHTa7P4S1WCXT7nUrPyljkjTfscbg5IK8kK
23LYFe9fss/DHwLo3xJvPF/g39mXxZ8N7TRtKmki1vxTqd5FfT3LLte1h0+WSQOGUnEpYemAcV9y0UDc2z8uvgT488Vaf+0D4s+N
Xxe+B3xe1zxleN9n0Gz0fwhLPa6PalSpCNK0Z37D5Ywo4MjEs0p2/qDbzfaLeKXY8W9Q2yQYZcjOCOxqSigmUuYKKKKCAooooAKK
KKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKAC
iiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigD//Z
`);

function jpeg(base64) {
  return `data:image/jpeg;base64,${base64.replace(/\s+/g, '')}`;
}

async function request(url, { body, token, statuses = [200] } = {}) {
  const response = await fetch(url, {
    method: body ? 'POST' : 'GET',
    redirect: 'error',
    signal: AbortSignal.timeout(15000),
    headers: {
      'Content-Type': 'application/json',
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
    },
    body: body ? JSON.stringify(body) : undefined,
  });
  const data = await response.json();
  if (!statuses.includes(response.status)) {
    throw new Error(`${response.status} · ${data.error?.message ?? 'Respuesta inesperada del emulador.'}`);
  }
  return { status: response.status, data };
}

async function account(role) {
  const email = `${role}@reusacocha.example.test`;
  const credentials = { email, password, returnSecureToken: true };
  const signIn = async () => {
    const result = await request(`${authUrl}/accounts:signInWithPassword?key=fake`, {
      body: credentials,
    });
    return result.data;
  };
  const registration = await request(`${authUrl}/accounts:signUp?key=fake`, {
    body: credentials,
    statuses: [200, 400],
  });

  let user = registration.data;
  if (registration.status === 400) {
    if (user.error?.message !== 'EMAIL_EXISTS') {
      throw new Error(`No se pudo crear ${email}: ${user.error?.message}`);
    }
    user = await signIn();
  }

  return { email, uid: user.localId, token: user.idToken };
}

function write(path, values, timestamps, { currentDocument, mask } = {}) {
  const fields = Object.fromEntries(Object.entries(values).map(([key, value]) => {
    const type = typeof value === 'number' ? 'integer' : typeof value;
    return [key, { [`${type}Value`]: type === 'integer' ? String(value) : value }];
  }));
  return {
    update: { name: `${documents}/${path}`, fields },
    updateTransforms: timestamps.map(fieldPath => ({ fieldPath, setToServerValue: 'REQUEST_TIME' })),
    ...(currentDocument ? { currentDocument } : {}),
    ...(mask ? { updateMask: { fieldPaths: mask } } : {}),
  };
}

const missing = { currentDocument: { exists: false } };

async function read(user, path) {
  const { data, status } = await request(`${firestoreUrl}/${path}`, {
    token: user.token,
    statuses: [200, 404],
  });
  return status === 200 ? data : null;
}

async function commit(user, writes) {
  await request(`${firestoreUrl}:commit`, { token: user.token, body: { writes } });
}

async function prepareProfile(user) {
  const path = `usuarios/${user.uid}`;
  const privatePath = `datosPrivados/${user.uid}`;
  const profile = await read(user, path);
  const personalData = {
    nombres: 'Cuenta',
    apellidos: 'Demostración',
    telefono: '70000001',
    zona: 'Cochabamba',
    departamento: 'Cochabamba',
  };
  const privateData = {
    ci: `DEMO-${user.uid.slice(0, 8)}`,
    fechaNacimiento: '2000-01-01',
    direccion: 'Dirección ficticia para demostración',
  };
  if (profile) {
    await commit(user, [write(path, personalData, [], {
      mask: Object.keys(personalData),
      currentDocument: { exists: true },
    })]);
  } else {
    await commit(user, [write(path, {
      email: user.email,
      ...personalData,
      versionTerminos: termsVersion,
    }, ['aceptoTerminosEn'], missing)]);
  }
  const privateProfile = await read(user, privatePath);
  await commit(user, [write(privatePath, privateData, [], privateProfile
    ? { mask: Object.keys(privateData), currentDocument: { exists: true } }
    : missing)]);
}

async function prepareDemoRole(superUser) {
  const path = `roles/${superUser.uid}`;
  const existing = await read(superUser, path);
  if (!existing) {
    await commit({ token: 'owner' }, [write(path, { role: 'superUsuario' }, [], missing)]);
  } else if (existing.fields.role?.stringValue !== 'superUsuario') {
    throw new Error('El rol de la cuenta ficticia ya existe con otro valor.');
  }
}

async function listing(moderator, seller, details, { approve = false } = {}) {
  const path = `listings/${details.id}`;
  let document = await read(moderator, path);
  if (!document) {
    const listingFields = {
      ...details,
      propietarioUid: seller.uid,
      marca: 'Marca de muestra',
      modelo: 'Serie Demo',
      condicion: 'Bueno',
      descripcion: 'Equipo ficticio para recorrer el catálogo y probar el flujo de ReUsa Cocha.',
      imagenURL: demoPhoto,
      estado: 'pending',
      version: 1,
    };
    const proof = {
      propietarioUid: seller.uid,
      comprobante: demoProof,
      declaracionPropiedad: true,
      serial: 'FICTICIO-REUSA',
      imei: '',
    };
    await commit(seller, [
      write(path, listingFields, ['creadoEn', 'actualizadoEn'], missing),
      write(`revisionesPropiedad/${details.id}`, proof, ['actualizadoEn'], missing),
    ]);
    document = await read(moderator, path);
  }

  if (document.fields.propietarioUid.stringValue !== seller.uid) {
    throw new Error(`El ID ${details.id} ya pertenece a otro perfil local.`);
  }

  const fields = document.fields;
  const pristine = fields.estado.stringValue === 'pending'
    && fields.version.integerValue === '1'
    && fields.creadoEn.timestampValue === fields.actualizadoEn.timestampValue;
  if (approve && pristine) {
    await commit(moderator, [write(path, {
      estado: 'approved',
      revisadoPor: moderator.uid,
    }, ['actualizadoEn', 'revisadoEn'], {
      currentDocument: { updateTime: document.updateTime },
      mask: ['estado', 'revisadoPor'],
    })]);
    document = await read(moderator, path);
  }

  return { id: details.id, fields: document.fields };
}

async function purchase(moderator, buyer, listing) {
  if (listing.fields.estado.stringValue !== 'approved') return;
  const path = `solicitudesCompra/${listing.id}_${buyer.uid}`;
  if (await read(moderator, path)) return;
  await commit(buyer, [write(path, {
    anuncioId: listing.id,
    compradorUid: buyer.uid,
    vendedorUid: listing.fields.propietarioUid.stringValue,
    titulo: listing.fields.titulo.stringValue,
    precioCentavos: Number(listing.fields.precioCentavos.integerValue),
    versionAnuncio: Number(listing.fields.version.integerValue),
    mensaje: '¡Hola! Me interesa el equipo. ¿Podemos coordinar la entrega?',
    estado: 'pending',
  }, ['creadoEn'], missing)]);
}

async function report(moderator, reporter, listing) {
  if (listing.fields.estado.stringValue !== 'approved') return;
  const path = `reportes/${listing.id}_${reporter.uid}`;
  if (await read(moderator, path)) return;
  await commit(reporter, [write(path, {
    anuncioId: listing.id,
    reportanteUid: reporter.uid,
    propietarioUid: listing.fields.propietarioUid.stringValue,
    motivo: 'Información engañosa',
    detalle: 'Reporte ficticio para comprobar la revisión desde el panel.',
    evidencia: 'data:image/jpeg;base64,/9j/',
    estado: 'pending',
  }, ['creadoEn'], missing)]);
}

async function main() {
  const [moderator, seller, buyer] = await Promise.all([
    account('superusuario'),
    account('usuario'),
    account('comprador'),
  ]);
  await prepareDemoRole(moderator);
  await Promise.all([moderator, seller, buyer].map(prepareProfile));
  await listing(moderator, seller, {
    id: 'reusa-demo-monitor', titulo: 'Monitor de 24 pulgadas',
    categoria: 'Electrónica', precioCentavos: 56000,
  });
  const laptop = await listing(moderator, seller, {
    id: 'reusa-demo-portatil', titulo: 'Portátil para estudio',
    categoria: 'Electrónica', precioCentavos: 185000,
  }, { approve: true });
  const drill = await listing(moderator, buyer, {
    id: 'reusa-demo-taladro', titulo: 'Taladro inalámbrico',
    categoria: 'Herramientas', precioCentavos: 29500,
  }, { approve: true });
  await Promise.all([
    purchase(moderator, buyer, laptop),
    purchase(moderator, seller, drill),
    report(moderator, buyer, laptop),
  ]);

  console.log(`Datos ficticios listos en ${project}.`);
  console.log(`Usuario: ${seller.email}`);
  console.log(`SuperUsuario: ${moderator.email}`);
  console.log(`Comprador de prueba: ${buyer.email}`);
  console.log(`Contraseña de las cuentas ficticias: ${password}`);
}

try {
  await main();
} catch (error) {
  console.error(`No se pudieron preparar los datos. ${error.message}`);
  console.error(`Comprueba que Authentication y Firestore Emulator estén activos con --project ${project}.`);
  process.exitCode = 1;
}
