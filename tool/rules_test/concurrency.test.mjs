// Concurrency test (backend step B9): 50 students press Confirm at the same
// moment for a section with 35 seats. Each runs the app's enrolment
// transaction against the Firestore emulator with the real rules.
// Exactly 35 must get a seat; the counter must say 35; nobody twice.
import { after, before, test } from 'node:test';
import assert from 'node:assert/strict';
import { as, enrol, section, seed, startEnv } from './fixture.mjs';

const SEATS = 35;
const STUDENTS = 50;
const ids = Array.from({ length: STUDENTS }, (_, i) => `2330001${String(i).padStart(2, '0')}`);
const sectionId = 'CSE499-10-1';

let env;
before(async () => { env = await startEnv(); });
after(async () => { await env.cleanup(); });

test(`${STUDENTS} parallel enrolments on ${SEATS} seats: exactly ${SEATS} succeed`, { timeout: 180000 }, async () => {
  await seed(env, async (db) => {
    const batch = db.batch();
    batch.set(db.doc(`sections/${sectionId}`),
      section(sectionId, 'CSE 499', 10, 1, { capacity: SEATS, enrolled: 0, room: 35 }));
    for (const id of ids) {
      batch.set(db.doc(`users/uid-${id}`), { username: id, key: id, role: 'student', name: id, disabled: false });
      batch.set(db.doc(`students/${id}`), {
        id, name: id, semesterNo: 10, clearanceStatus: 'cleared', lockedGroup: null,
        activeEnrollments: {}, passedCourses: [],
      });
    }
    await batch.commit();
  });

  // The app (FirebaseApiService._advising) runs the whole transaction again,
  // up to 6 times with a short random pause, when Firestore reports
  // contention (aborted, failed-precondition, or a commit refused because
  // the seat count moved); after that it says "Many students are advising
  // at this moment. Please try again." Here such a student taps Confirm again.
  async function confirm(db, id) {
    for (let attempt = 1; attempt <= 6; attempt++) {
      try {
        await enrol(db, id, [sectionId]);
        return 'enrolled';
      } catch (e) {
        if (/is full/.test(e.message)) return 'full';
        if (!/permission|aborted|failed.precondition/i.test(`${e.code} ${e.message}`)) return `error: ${e.message}`;
        await new Promise((r) => setTimeout(r, 50 * attempt + Math.random() * 100 * attempt));
      }
    }
    return 'busy';
  }

  let tappedAgain = 0;
  const outcomes = await Promise.all(ids.map(async (id) => {
    const db = as(env, `uid-${id}`);
    for (let tap = 1; tap <= 3; tap++) {
      const result = await confirm(db, id);
      if (result !== 'busy') return result;
      tappedAgain++;
    }
    return 'busy';
  }));

  const count = (o) => outcomes.filter((x) => x === o).length;
  let enrolments = 0;
  let counter = 0;
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    enrolments = (await db.collection('enrollments').where('sectionId', '==', sectionId).get()).size;
    counter = (await db.doc(`sections/${sectionId}`).get()).data().parts['1'].enrolled;
  });
  console.log(`  enrolled ${count('enrolled')}, full ${count('full')}, "please try again" ${tappedAgain}x; ` +
    `enrolment documents ${enrolments}, seat counter ${counter}`);
  assert.deepEqual(outcomes.filter((o) => o.startsWith('error') || o === 'busy'), [], 'every student got an answer');
  assert.equal(count('enrolled'), SEATS);
  assert.equal(count('full'), STUDENTS - SEATS);
  assert.equal(enrolments, SEATS, 'one enrolment per seat, nobody twice');
  assert.equal(counter, SEATS, 'the seat counter matches');
});
