// Shared setup for the Security Rules tests (Firestore emulator, real rules).
// The helpers write exactly what the app's transactions write
// (lib/services/advising_transaction.dart), so the tests check the rules
// against the app's real behaviour; options let a test break one detail.
import { readFileSync } from 'node:fs';
import { initializeTestEnvironment } from '@firebase/rules-unit-testing';
import firebase from 'firebase/compat/app';
import 'firebase/compat/firestore';

export const PROJECT = 'demo-edu-advising';
export const now = () => firebase.firestore.FieldValue.serverTimestamp();
export const remove = () => firebase.firestore.FieldValue.delete();
export const increment = (n) => firebase.firestore.FieldValue.increment(n);

export async function startEnv() {
  return initializeTestEnvironment({
    projectId: PROJECT,
    firestore: { rules: readFileSync(new URL('../../firestore.rules', import.meta.url), 'utf8') },
  });
}

// ------------------------------------------------------------------ accounts

export const users = {
  'uid-233000001': { username: '233000001', key: '233000001', role: 'student', name: 'Ayesha' },
  'uid-233000002': { username: '233000002', key: '233000002', role: 'student', name: 'Tanvir' },
  'uid-233000004': { username: '233000004', key: '233000004', role: 'student', name: 'Not Cleared' },
  'uid-233000005': { username: '233000005', key: '233000005', role: 'student', name: 'Locked G4' },
  'uid-233000006': { username: '233000006', key: '233000006', role: 'student', name: 'Semester 7' },
  'uid-233000009': { username: '233000009', key: '233000009', role: 'student', name: 'Deleted', disabled: true },
  'uid-TRINA': { username: 'TRINA', key: 'TRINA', role: 'instructor', name: 'Trina', shortName: 'TRINA', isDean: false },
  'uid-DRMK': { username: 'Dr. MK', key: 'DRMK', role: 'instructor', name: 'Dr. MK', shortName: 'Dr. MK', isDean: true },
  'uid-ADMIN': { username: 'admin', key: 'ADMIN', role: 'admin', name: 'Administrator' },
};

const student = (id, semesterNo, extra = {}) => ({
  id, name: users[`uid-${id}`]?.name ?? id, semesterNo, clearanceStatus: 'cleared', clearanceType: 'automatic',
  specialConsideration: false, cgpa: 3.5, creditsDone: 100, dues: 0, paidAmount: 0, requiredAmount: 0,
  lockedGroup: null, activeEnrollments: {}, passedCourses: ['CSE 101'], phone: '', email: '', photoUrl: '',
  ...extra,
});

export const students = {
  233000001: student('233000001', 10),
  233000002: student('233000002', 10),
  233000004: student('233000004', 10, { clearanceStatus: 'notCleared' }),
  233000005: student('233000005', 10, {
    lockedGroup: 4,
    activeEnrollments: { 'CSE443-10-4': { courseCode: 'CSE 443', sectionNo: 4, semesterNo: 10, groupNo: 4, type: 'regular' } },
  }),
  233000006: student('233000006', 7),
  233000009: student('233000009', 10),
};

// ------------------------------------------------------------------ sections

export const section = (id, courseCode, semesterNo, groupNo, opts = {}) => {
  const partOrder = opts.partOrder ?? [groupNo];
  return {
    id, courseCode, title: courseCode, credits: 3, semesterNo, groupNo, partOrder,
    parts: Object.fromEntries(partOrder.map((n) => [String(n), {
      capacity: opts.capacity ?? 30, enrolled: opts.enrolled ?? 10, roomCapacity: opts.room ?? 35,
    }])),
    facultyShorts: opts.faculty ?? ['TRINA'],
    prereqs: opts.prereqs ?? [],
  };
};

// Semester 10, Section 3: seven courses, like the biggest real group ("Select all").
export const group3 = Array.from({ length: 7 }, (_, i) =>
  section(`CSE4${i}0-10-3`, `CSE 4${i}0`, 10, 3, { prereqs: i === 0 ? ['CSE 101'] : [] }));

export const sections = [
  ...group3,
  section('CSE443-10-4', 'CSE 443', 10, 4),
  section('CSE459-10-3', 'CSE 459', 10, 3, { prereqs: ['CSE 999'] }),
  section('CSE463-10-3', 'CSE 463', 10, 3, { capacity: 30, enrolled: 30 }),
  section('CSE225-5-6', 'CSE 225', 5, 6),
  section('CSE101-1-1', 'CSE 101', 1, 1, { faculty: ['ANB'] }),
  section('CSE112-1-1', 'CSE 112', 1, 1, { capacity: 30, room: 28 }),
  section('CSE312-6-1', 'CSE 312', 6, 1, { partOrder: [1, 4, 5], capacity: 20, enrolled: 5, room: 28 }),
];

export const sectionById = Object.fromEntries(sections.map((s) => [s.id, s]));

export async function seed(env, extra = async () => {}) {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    const batch = db.batch();
    for (const [uid, u] of Object.entries(users)) batch.set(db.doc(`users/${uid}`), { disabled: false, ...u });
    for (const s of Object.values(students)) {
      batch.set(db.doc(`students/${s.id}`), s);
      batch.set(db.doc(`students/${s.id}/finance/summary`), { semesterFee: 50000, waiver: 0, previousDues: 0, paid: 50000, requiredAmount: 0 });
      batch.set(db.doc(`students/${s.id}/transcript/CSE101`), { courseCode: 'CSE 101', grade: 'A' });
    }
    for (const s of sections) batch.set(db.doc(`sections/${s.id}`), s);
    batch.set(db.doc('settings/windows'), { regularOpen: true, extraOpen: true, semester: 'Fall 2026' });
    batch.set(db.doc('enrollments/233000005_CSE443-10-4'), {
      studentId: '233000005', sectionId: 'CSE443-10-4', courseCode: 'CSE 443', title: 'CSE 443', credits: 3,
      semesterNo: 10, groupNo: 4, sectionNo: 4, type: 'regular', status: 'enrolled', byUser: '233000005',
      createdAt: new Date(), droppedBy: null, droppedAt: null,
    });
    batch.set(db.doc('notifications/n1'), { userId: '233000001', title: 'Hi', body: 'x', read: false, createdAt: new Date() });
    batch.set(db.doc('notifications/n2'), { userId: '233000002', title: 'Hi', body: 'x', read: false, createdAt: new Date() });
    batch.set(db.doc('auditLogs/a1'), { actorId: 'admin', action: 'NOTICE', timestamp: new Date() });
    batch.set(db.doc('usernames/233000001'), { uid: 'uid-233000001', role: 'student' });
    await batch.commit();
    await extra(db);
  });
}

export const as = (env, uid) => env.authenticatedContext(uid).firestore();

// ------------------------------------------------------- the app's writes

export function audit(actorId, action) {
  return { actorId, actorRole: 'x', action, targetId: 'x', details: 'test', bypassedClearance: false, timestamp: now() };
}

/**
 * The app's advising transaction (enrollSelected / staffAdvise / promotion):
 * reads the student and sections, takes the first part with a free seat,
 * then writes enrolment, seat (increment +1 and lastAt), the student's course list and
 * lock, the waitlist clean-up and the audit entry.
 * `opts.cheat` changes one detail to prove the rules refuse it.
 */
export async function enrol(db, studentId, sectionIds, opts = {}) {
  const by = opts.by ?? studentId;
  const cheat = opts.cheat ?? {};
  return db.runTransaction(async (tx) => {
    const st = (await tx.get(db.doc(`students/${studentId}`))).data();
    const secs = [];
    for (const id of sectionIds) secs.push({ id, ...(await tx.get(db.doc(`sections/${id}`))).data() });
    const updates = {};
    for (const s of secs) {
      const n = s.partOrder.find((p) => s.parts[String(p)].enrolled < s.parts[String(p)].capacity);
      if (n === undefined && !cheat.ignoreFull) throw new Error(`${s.courseCode} is full`);
      const part = String(n ?? s.partOrder[0]);
      const type = s.semesterNo === st.semesterNo ? 'regular' : 'extra';
      const e = {
        studentId, sectionId: s.id, courseCode: s.courseCode, title: s.title, credits: s.credits,
        semesterNo: s.semesterNo, groupNo: s.groupNo, sectionNo: Number(part), type, status: 'enrolled',
        createdAt: now(), byUser: by, droppedBy: null, droppedAt: null, ...(cheat.enrollment ?? {}),
      };
      if (!cheat.noEnrollment) tx.set(db.doc(`enrollments/${studentId}_${s.id}`), e);
      if (!cheat.noSeat) {
        tx.update(db.doc(`sections/${s.id}`), {
          [`parts.${part}.enrolled`]: increment(cheat.seats ?? 1),
          [`parts.${part}.lastAt`]: now(),
        });
      }
      updates[`activeEnrollments.${s.id}`] = {
        courseCode: s.courseCode, sectionNo: Number(part), semesterNo: s.semesterNo, groupNo: s.groupNo, type,
      };
      if (type === 'regular') updates.lockedGroup = s.groupNo;
      tx.delete(db.doc(`waitlist/${studentId}_${s.id}`));
    }
    if (!cheat.noStudent) tx.update(db.doc(`students/${studentId}`), { lockedGroup: st.lockedGroup ?? null, ...updates });
    tx.set(db.collection('auditLogs').doc(), audit(by, 'ENROLL'));
  });
}

/** The app's staff drop: enrolment dropped, seat increment -1 (lastAt), student's list, audit. */
export async function drop(db, actorId, enrollmentId, opts = {}) {
  return db.runTransaction(async (tx) => {
    const ref = db.doc(`enrollments/${enrollmentId}`);
    const e = (await tx.get(ref)).data();
    await tx.get(db.doc(`sections/${e.sectionId}`));
    const part = String(e.sectionNo);
    tx.update(ref, { status: 'dropped', droppedBy: actorId, droppedAt: now() });
    if (!opts.noSeat) {
      tx.update(db.doc(`sections/${e.sectionId}`), {
        [`parts.${part}.enrolled`]: increment(-1),
        [`parts.${part}.lastAt`]: now(),
      });
    }
    tx.update(db.doc(`students/${e.studentId}`), { [`activeEnrollments.${e.sectionId}`]: remove(), lockedGroup: null });
    tx.set(db.collection('auditLogs').doc(), audit(actorId, 'DROP_BY_FACULTY'));
  });
}

/** The app's seat change of one part (changeSeats): only the capacity and lastAt. */
export async function setSeats(db, actorId, sectionId, part, capacity) {
  return db.runTransaction(async (tx) => {
    await tx.get(db.doc(`sections/${sectionId}`));
    tx.update(db.doc(`sections/${sectionId}`), {
      [`parts.${part}.capacity`]: capacity,
      [`parts.${part}.lastAt`]: now(),
    });
    tx.set(db.collection('auditLogs').doc(), audit(actorId, 'SEAT_CHANGE'));
  });
}
