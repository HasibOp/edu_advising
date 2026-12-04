// Security Rules tests (backend step B9) on the Firestore emulator with the
// real firestore.rules. Run from this folder:  npm test
import { after, before, beforeEach, describe, test } from 'node:test';
import assert from 'node:assert/strict';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import { as, audit, drop, enrol, group3, now, remove, seed, setSeats, startEnv } from './fixture.mjs';

let env;
before(async () => { env = await startEnv(); });
after(async () => { await env.cleanup(); });
beforeEach(async () => { await seed(env); });

const ayesha = () => as(env, 'uid-233000001');
const tanvir = () => as(env, 'uid-233000002');
const trina = () => as(env, 'uid-TRINA');
const dean = () => as(env, 'uid-DRMK');
const admin = () => as(env, 'uid-ADMIN');

async function data(path) {
  let result;
  await env.withSecurityRulesDisabled(async (ctx) => { result = (await ctx.firestore().doc(path).get()).data(); });
  return result;
}

async function setWindows(fields) {
  await env.withSecurityRulesDisabled(async (ctx) => { await ctx.firestore().doc('settings/windows').update(fields); });
}

describe('who may read', () => {
  test('no login, a bare login without profile, and a disabled account read nothing', async () => {
    await assertFails(env.unauthenticatedContext().firestore().doc('sections/CSE400-10-3').get());
    await assertFails(as(env, 'uid-nobody').doc('sections/CSE400-10-3').get());
    await assertFails(as(env, 'uid-233000009').doc('sections/CSE400-10-3').get());
    await assertSucceeds(ayesha().doc('sections/CSE400-10-3').get());
  });

  test('a student reads only their own records', async () => {
    const db = ayesha();
    await assertSucceeds(db.doc('students/233000001').get());
    await assertSucceeds(db.doc('students/233000001/finance/summary').get());
    await assertSucceeds(db.doc('students/233000001/transcript/CSE101').get());
    await assertFails(db.doc('students/233000002').get());
    await assertFails(db.doc('students/233000002/finance/summary').get());
    await assertFails(db.collection('students').get());
    await assertSucceeds(db.collection('enrollments').where('studentId', '==', '233000001').where('status', '==', 'enrolled').get());
    await assertFails(db.collection('enrollments').where('studentId', '==', '233000005').get());
    await assertFails(db.doc('enrollments/233000005_CSE443-10-4').get());
    await assertSucceeds(db.collection('notifications').where('userId', '==', '233000001').get());
    await assertFails(db.collection('notifications').where('userId', '==', '233000002').get());
    await assertFails(db.doc('notifications/n2').get());
    await assertFails(db.collection('specialRequests').get());
    await assertFails(db.collection('auditLogs').get());
    await assertFails(db.doc('users/uid-233000002').get());
    await assertFails(db.doc('usernames/233000001').get());
    await assertSucceeds(db.doc('users/uid-233000001').get());
  });

  test('faculty read every student and the audit log; only the Administrator reads logins', async () => {
    await assertSucceeds(trina().collection('students').get());
    await assertSucceeds(trina().doc('students/233000002/finance/summary').get());
    await assertSucceeds(trina().collection('auditLogs').get());
    await assertFails(trina().doc('usernames/233000001').get());
    await assertSucceeds(admin().doc('usernames/233000001').get());
    await assertSucceeds(admin().doc('users/uid-233000002').get());
  });
});

describe('a student enrols', () => {
  test('the app\'s transaction goes through: seat +1, enrolment, course list, lock', async () => {
    await assertSucceeds(enrol(ayesha(), '233000001', ['CSE400-10-3']));
    assert.equal((await data('sections/CSE400-10-3')).parts['3'].enrolled, 11);
    assert.equal((await data('students/233000001')).lockedGroup, 3);
    assert.equal((await data('enrollments/233000001_CSE400-10-3')).status, 'enrolled');
  });

  test('"Select all" of 7 courses fits in the 20 rule reads of one transaction', async () => {
    await assertSucceeds(enrol(ayesha(), '233000001', group3.map((s) => s.id)));
    for (const s of group3) assert.equal((await data(`sections/${s.id}`)).parts['3'].enrolled, 11);
  });

  test('a seat without an enrolment, or an enrolment without a seat, is refused', async () => {
    await assertFails(enrol(ayesha(), '233000001', ['CSE400-10-3'], { cheat: { noEnrollment: true } }));
    await assertFails(enrol(ayesha(), '233000001', ['CSE400-10-3'], { cheat: { noSeat: true } }));
    await assertFails(enrol(ayesha(), '233000001', ['CSE400-10-3'], { cheat: { seats: 2 } }));
    await assertFails(enrol(ayesha(), '233000001', ['CSE400-10-3'], { cheat: { noStudent: true } }));
    // Raising a seat counter by hand.
    await assertFails(ayesha().doc('sections/CSE400-10-3').update({ 'parts.3.enrolled': 11, 'parts.3.lastAt': now() }));
  });

  test('a full section, another student, a wrong part or type are refused', async () => {
    await assertFails(enrol(ayesha(), '233000001', ['CSE463-10-3'], { cheat: { ignoreFull: true } }));
    await assertFails(enrol(ayesha(), '233000002', ['CSE400-10-3']));
    await assertFails(enrol(ayesha(), '233000001', ['CSE400-10-3'], { cheat: { enrollment: { sectionNo: 9 } } }));
    await assertFails(enrol(ayesha(), '233000001', ['CSE400-10-3'], { cheat: { enrollment: { type: 'extra' } } }));
    await assertFails(enrol(ayesha(), '233000001', ['CSE400-10-3'], { cheat: { enrollment: { byUser: 'Dr. MK' } } }));
  });

  test('Not cleared, closed window, other semester, other section, missing prerequisite: refused', async () => {
    await assertFails(enrol(as(env, 'uid-233000004'), '233000004', ['CSE400-10-3']));
    await assertFails(enrol(as(env, 'uid-233000005'), '233000005', ['CSE410-10-3']), 'locked to Section 4');
    await assertFails(enrol(ayesha(), '233000001', ['CSE459-10-3']), 'CSE 999 not passed');
    await assertFails(enrol(ayesha(), '233000001', ['CSE225-5-6'], { cheat: { enrollment: { type: 'regular' } } }));
    await setWindows({ regularOpen: false });
    await assertFails(enrol(ayesha(), '233000001', ['CSE400-10-3']));
  });

  test('a student cannot drop, cannot edit their course list, clearance, dues or CGPA', async () => {
    const db = as(env, 'uid-233000005');
    await assertFails(drop(db, '233000005', '233000005_CSE443-10-4'));
    await assertFails(db.doc('students/233000005').update({ 'activeEnrollments.CSE443-10-4': remove() }));
    await assertFails(db.doc('students/233000005').update({ lockedGroup: 3 }));
    for (const field of [{ clearanceStatus: 'special' }, { paidAmount: 999999 }, { cgpa: 4 }, { semesterNo: 11 }]) {
      await assertFails(ayesha().doc('students/233000001').update(field));
    }
    await assertSucceeds(ayesha().doc('students/233000001').update({ phone: '01700000000' }));
  });
});

describe('faculty and the Dean', () => {
  test('faculty advise and drop in their own sections only; the Dean in any', async () => {
    await assertSucceeds(enrol(trina(), '233000002', ['CSE400-10-3'], { by: 'TRINA' }));
    await assertFails(enrol(trina(), '233000006', ['CSE101-1-1'], { by: 'TRINA' }));
    await assertSucceeds(enrol(dean(), '233000006', ['CSE101-1-1'], { by: 'Dr. MK' }));
    await assertSucceeds(drop(trina(), 'TRINA', '233000002_CSE400-10-3'));
    assert.equal((await data('sections/CSE400-10-3')).parts['3'].enrolled, 10);
    await assertFails(drop(trina(), 'TRINA', '233000006_CSE101-1-1'));
    await assertSucceeds(drop(dean(), 'Dr. MK', '233000006_CSE101-1-1'));
  });

  test('a drop must free its seat in the same write', async () => {
    await assertFails(drop(dean(), 'Dr. MK', '233000005_CSE443-10-4', { noSeat: true }));
  });

  test('seats stay between the enrolment and the room capacity', async () => {
    await assertFails(setSeats(trina(), 'TRINA', 'CSE400-10-3', 3, 9), 'below the 10 enrolled');
    await assertFails(setSeats(trina(), 'TRINA', 'CSE400-10-3', 3, 36), 'above the room (35)');
    await assertSucceeds(setSeats(trina(), 'TRINA', 'CSE400-10-3', 3, 35));
    await assertFails(setSeats(trina(), 'TRINA', 'CSE101-1-1', 1, 31), 'not her course');
    await assertSucceeds(setSeats(dean(), 'Dr. MK', 'CSE101-1-1', 1, 31));
    await assertSucceeds(setSeats(trina(), 'TRINA', 'CSE312-6-1', 4, 25), 'one part of a 3-part section');
    await assertFails(setSeats(trina(), 'TRINA', 'CSE312-6-1', 5, 29));
  });

  test('a seeded lab above its room (CSE 112: 30 seats, room 28) can still enrol and go down', async () => {
    await assertSucceeds(enrol(dean(), '233000006', ['CSE112-1-1'], { by: 'Dr. MK' }));
    await assertFails(setSeats(dean(), 'Dr. MK', 'CSE112-1-1', 1, 31));
    await assertSucceeds(setSeats(dean(), 'Dr. MK', 'CSE112-1-1', 1, 28));
  });

  test('students and the Administrator cannot change seat capacities', async () => {
    await assertFails(setSeats(ayesha(), '233000001', 'CSE400-10-3', 3, 31));
    await assertFails(setSeats(admin(), 'admin', 'CSE400-10-3', 3, 31));
  });
});

describe('waitlist and requests', () => {
  const join = (db, studentId, sectionId) =>
    db.doc(`waitlist/${studentId}_${sectionId}`).set({ studentId, sectionId, sectionLabel: 'x', title: 'x', createdAt: now() });

  test('a student joins the waitlist of a full section of their semester only', async () => {
    await assertSucceeds(join(ayesha(), '233000001', 'CSE463-10-3'));
    await assertFails(join(tanvir(), '233000002', 'CSE400-10-3'), 'still has seats');
    await assertFails(join(tanvir(), '233000001', 'CSE463-10-3'), 'in another name');
    await assertFails(join(as(env, 'uid-233000004'), '233000004', 'CSE463-10-3'), 'Not cleared');
  });

  const request = (sectionId, courseCode, extra = {}) => ({
    studentId: '233000006', studentName: 'x', sectionId, sectionLabel: 'x', courseCode, title: 'x', semesterNo: 5,
    kind: 'add', reason: 'retake', comment: '', status: 'pending', decidedBy: null, facultyComment: null,
    decidedAt: null, createdAt: now(), facultyShorts: ['TRINA'], ...extra,
  });

  test('extra requests go to the section\'s real teachers, in the extra window only', async () => {
    const db = as(env, 'uid-233000006');
    await assertFails(db.doc('extraRequests/233000006_CSE225_ADD').set(request('CSE225-5-6', 'CSE 225', { facultyShorts: ['ANB'] })));
    await assertSucceeds(db.doc('extraRequests/233000006_CSE225_ADD').set(request('CSE225-5-6', 'CSE 225')));
    await assertFails(ayesha().doc('extraRequests/233000001_CSE400_ADD').set(
      request('CSE400-10-3', 'CSE 400', { studentId: '233000001' })), 'own semester: use regular advising');
    await setWindows({ extraOpen: false });
    await assertFails(db.doc('extraRequests/233000006_CSE101_ADD').set(request('CSE101-1-1', 'CSE 101', { facultyShorts: ['ANB'] })));
  });
});

describe('audit log and Administrator content', () => {
  test('audit entries: own name and server time only; nobody edits or deletes them', async () => {
    await assertSucceeds(ayesha().collection('auditLogs').add(audit('233000001', 'ENROLL')));
    await assertFails(ayesha().collection('auditLogs').add(audit('233000002', 'ENROLL')));
    await assertFails(ayesha().collection('auditLogs').add({ ...audit('233000001', 'ENROLL'), timestamp: new Date(2020, 1, 1) }));
    for (const db of [admin(), dean()]) {
      await assertFails(db.doc('auditLogs/a1').update({ details: 'changed' }));
      await assertFails(db.doc('auditLogs/a1').delete());
    }
  });

  test('only the Administrator writes notices, windows and FAQs; nobody writes enrolments by hand', async () => {
    const notice = { title: 'x', body: 'x', category: 'General', pinned: false, createdBy: 'admin', createdAt: now() };
    await assertSucceeds(admin().collection('notices').add(notice));
    await assertFails(trina().collection('notices').add(notice));
    await assertFails(ayesha().doc('settings/windows').update({ regularOpen: false }));
    await assertFails(trina().collection('faqs').add({ question: 'x', answer: 'x' }));
    await assertFails(admin().doc('enrollments/233000002_CSE400-10-3').set({ studentId: '233000002', status: 'enrolled' }));
  });
});
