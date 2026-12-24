// The Manba Firebase project, for the link page. Not secret: access is
// controlled by firebase/firestore.rules. The same values as
// dashboard/lib/data/firebase/firebase_options.dart.
const live = {
  projectId: 'manba-phase0', apiKey: 'AIzaSyDOt-ft7HBPZxGHDN9xcuGpM7BKPwsQqgY',
};

const local = ['localhost', '127.0.0.1'].includes(globalThis.location?.hostname);

export const config = local
  ? { projectId: 'demo-manba', apiKey: 'demo', origin: 'http://127.0.0.1:8089' }
  : { ...live, origin: 'https://firestore.googleapis.com' };
