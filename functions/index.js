const {getAuth} = require('firebase-admin/auth');
const {initializeApp} = require('firebase-admin/app');
const {getFirestore} = require('firebase-admin/firestore');
const {HttpsError, onCall} = require('firebase-functions/https');
const {defineString} = require('firebase-functions/params');
const {findProfileByIdentity, verifyPassword} = require('./identity_login');

initializeApp();

const webApiKey = defineString('CORAZON_FIREBASE_WEB_API_KEY');
const firestore = getFirestore();

exports.signInWithIdentity = onCall(
  {
    region: 'asia-southeast2',
    timeoutSeconds: 15,
    memory: '256MiB',
    maxInstances: 5,
  },
  async (request) => {
    const identifier = request.data?.identifier;
    const password = request.data?.password;
    if (
      typeof identifier !== 'string' ||
      typeof password !== 'string' ||
      !identifier.trim() ||
      !password ||
      identifier.length > 128 ||
      password.length > 1024
    ) {
      throw new HttpsError('invalid-argument', 'Kredensial login tidak valid.');
    }

    const profile = await findProfileByIdentity(
      firestore,
      identifier.trim(),
    );
    const email = profile?.data()?.email?.toString().trim();
    if (!profile || !email) {
      throw new HttpsError(
        'unauthenticated',
        'Email atau NIM/NIP atau password salah.',
      );
    }

    const verification = await verifyPassword({
      email,
      password,
      apiKey: webApiKey.value(),
    });

    if (verification.status === 'unavailable') {
      throw new HttpsError(
        'unavailable',
        'Layanan login sedang tidak tersedia. Coba lagi nanti.',
      );
    }
    if (verification.status === 'rate-limited') {
      throw new HttpsError(
        'resource-exhausted',
        'Terlalu banyak percobaan login. Coba lagi nanti.',
      );
    }
    if (
      verification.status !== 'verified' ||
      verification.uid !== profile.id
    ) {
      throw new HttpsError(
        'unauthenticated',
        'Email atau NIM/NIP atau password salah.',
      );
    }

    const customToken = await getAuth().createCustomToken(profile.id);
    return {customToken};
  },
);
