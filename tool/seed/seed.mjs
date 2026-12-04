// Loads tool/seed/seed_data.json into the Firebase project and creates every login.
//
// 1. Export the data:  flutter test tool/seed/export_seed_test.dart   (from the project folder)
// 2. Seed (PowerShell, from tool/seed):
//      $env:EDU_DEMO_PASSWORD = "<the demo password>"
//      node seed.mjs --reset
//
// Options:
//   --key <file>   service-account key (default E:/edu_advising_secrets/service-account.json)
//   --reset        delete all app data first (logins are kept and get the demo password again)
//   --dry-run      only print what would be written
//
// The demo password is never stored in the repository: it comes from EDU_DEMO_PASSWORD.
// Never commit the service-account key.
import { readFileSync } from 'node:fs';
import { initializeApp, cert } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore, Timestamp } from 'firebase-admin/firestore';

const args = process.argv.slice(2);
const flag = (name) => args.includes(name);
const option = (name, fallback) => {
  const i = args.indexOf(name);
  return i >= 0 && args[i + 1] ? args[i + 1] : fallback;
};

const keyPath = option('--key', 'E:/edu_advising_secrets/service-account.json');
const reset = flag('--reset');
const dryRun = flag('--dry-run');
const password = process.env.EDU_DEMO_PASSWORD ?? '';
const EMAIL_DOMAIN = 'eduadvising.app';

if (!dryRun && password.length < 6) {
  console.error('Set the demo password first (at least 6 characters):');
  console.error('  PowerShell:  $env:EDU_DEMO_PASSWORD = "..."');
  process.exit(1);
}

const data = JSON.parse(readFileSync(new URL('./seed_data.json', import.meta.url), 'utf8'));
const key = JSON.parse(readFileSync(keyPath, 'utf8'));
initializeApp({ credential: cert(key) });
const auth = getAuth();
const db = getFirestore();
console.log(`Project: ${key.project_id}${dryRun ? ' (dry run)' : ''}`);
console.log(`Data exported at ${data.generatedAt}`);

// ISO date strings in these fields become Firestore timestamps.
const DATE_FIELDS = new Set([
  'createdAt', 'decidedAt', 'droppedAt', 'timestamp', 'date', 'opensAt', 'closesAt',
]);
function withTimestamps(value) {
  if (Array.isArray(value)) return value.map(withTimestamps);
  if (value && typeof value === 'object') {
    const out = {};
    for (const [k, v] of Object.entries(value)) {
      out[k] = DATE_FIELDS.has(k) && typeof v === 'string' ? Timestamp.fromDate(new Date(v)) : withTimestamps(v);
    }
    return out;
  }
  return value;
}
const codeId = (code) => code.replace(/\s+/g, '');
const emailOf = (userKey) => `${userKey.toLowerCase()}@${EMAIL_DOMAIN}`;

// Every top-level collection the app uses (deleted by --reset).
const COLLECTIONS = [
  'users', 'usernames', 'faculty', 'catalog', 'courses', 'sections', 'students',
  'enrollments', 'waitlist', 'extraRequests', 'specialRequests', 'settings', 'notices',
  'noticeReads', 'faqs', 'notifications', 'auditLogs',
];

async function resetData() {
  for (const name of COLLECTIONS) {
    if (dryRun) { console.log(`would delete ${name}`); continue; }
    await db.recursiveDelete(db.collection(name));
  }
  console.log('Deleted all app collections.');
}

// Creates or updates one login per account; returns username key -> uid.
async function upsertLogins() {
  const uids = {};
  let created = 0;
  let updated = 0;
  for (const u of data.users) {
    const email = emailOf(u.key);
    if (dryRun) { uids[u.key] = `uid-${u.key}`; continue; }
    try {
      const existing = await auth.getUserByEmail(email);
      await auth.updateUser(existing.uid, { password, displayName: u.name, disabled: false });
      uids[u.key] = existing.uid;
      updated++;
    } catch (e) {
      if (e.code !== 'auth/user-not-found') throw e;
      const made = await auth.createUser({ email, password, displayName: u.name });
      uids[u.key] = made.uid;
      created++;
    }
  }
  // Logins of accounts the Administrator added later are removed on --reset.
  if (reset && !dryRun) {
    const keep = new Set(Object.values(uids));
    let pageToken;
    const extra = [];
    do {
      const page = await auth.listUsers(1000, pageToken);
      for (const user of page.users) {
        if (user.email?.endsWith(`@${EMAIL_DOMAIN}`) && !keep.has(user.uid)) extra.push(user.uid);
      }
      pageToken = page.pageToken;
    } while (pageToken);
    if (extra.length) await auth.deleteUsers(extra);
    if (extra.length) console.log(`Removed ${extra.length} logins that are not in the seed.`);
  }
  console.log(`Logins: ${created} created, ${updated} updated (${data.users.length} total).`);
  return uids;
}

async function writeAll(uids) {
  const counts = {};
  const writer = dryRun ? null : db.bulkWriter();
  const set = (path, doc) => {
    const collection = path.split('/').slice(-2, -1)[0];
    counts[collection] = (counts[collection] ?? 0) + 1;
    if (writer) writer.set(db.doc(path), withTimestamps(doc));
  };

  for (const u of data.users) {
    const uid = uids[u.key];
    set(`users/${uid}`, {
      username: u.username,
      key: u.key,
      role: u.role,
      name: u.name,
      shortName: u.shortName ?? null,
      isDean: u.isDean ?? false,
      disabled: false,
    });
    set(`usernames/${u.key}`, { uid, email: emailOf(u.key), username: u.username, role: u.role });
  }

  for (const f of data.faculty) set(`faculty/${f.key}`, f);

  const catalog = data.catalog;
  set('catalog/routine', { days: catalog.routine.days, rows: catalog.routine.rows.map((r) => ({
    day: r[0], type: r[1], time: r[2], room: r[3], course: r[4], faculty: r[5],
  })) });
  set('catalog/exams', { semesters: catalog.exams });
  set('catalog/prerequisites', { courses: catalog.prerequisites });
  set('catalog/offer', { semesters: catalog.offer });

  const courses = {};
  for (const [sem, offer] of Object.entries(catalog.offer)) {
    for (const c of offer.courses) {
      courses[c.code] ??= { code: c.code, title: c.title, credits: c.credits, semesters: [] };
      courses[c.code].semesters.push(Number(sem));
    }
  }
  for (const c of Object.values(courses)) set(`courses/${codeId(c.code)}`, c);

  for (const s of data.sections) set(`sections/${s.id}`, s);

  for (const s of data.students) {
    const { transcript, finance, payments, ...student } = s;
    set(`students/${s.id}`, { ...student, photo: '' });
    for (const t of transcript) set(`students/${s.id}/transcript/${codeId(t.courseCode)}`, t);
    set(`students/${s.id}/finance/summary`, finance);
    payments.forEach((p, i) => set(`students/${s.id}/payments/${p.txnId || `P${i + 1}`}`, p));
  }

  for (const e of data.enrollments) set(`enrollments/${e.id}`, e);
  for (const w of data.waitlist) {
    const { id, position, ...rest } = w;
    set(`waitlist/${w.studentId}_${w.sectionId}`, rest);
  }
  for (const r of data.extraRequests) set(`extraRequests/${r.id}`, r);
  for (const n of data.notices) set(`notices/${n.id}`, { ...n, createdBy: 'admin' });
  for (const f of data.faqs) set(`faqs/${f.id}`, f);
  for (const n of data.notifications) set(`notifications/${n.id}`, n);
  for (const a of data.auditLogs) set(`auditLogs/${a.id}`, a);
  set('settings/windows', data.windows);

  if (writer) await writer.close();
  const total = Object.values(counts).reduce((a, b) => a + b, 0);
  console.log(`Documents ${dryRun ? 'to write' : 'written'}: ${total}`);
  for (const [name, n] of Object.entries(counts).sort()) console.log(`  ${name}: ${n}`);
}

if (reset) await resetData();
const uids = await upsertLogins();
await writeAll(uids);
console.log('Seed finished.');
