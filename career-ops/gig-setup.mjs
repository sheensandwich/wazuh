// Run from /opt/career-ops: node gig-setup.mjs [portals.yml]
// Adds gig/contract + Windows sysadmin + security targeting. Idempotent; backs up first; validates the YAML before writing.
import fs from 'node:fs';
import path from 'node:path';
import { createRequire } from 'node:module';

const root = process.cwd();
const yaml = createRequire(path.join(root, 'package.json'))('js-yaml');
const file = process.argv[2] || path.join(root, 'portals.yml');
const src = fs.readFileSync(file, 'utf8');
const doc = yaml.load(src) || {};
const lines = src.split('\n');

const titles = [
  'Systems Administrator', 'System Administrator', 'Sysadmin', 'IT Administrator', 'Windows Administrator', 'Windows Engineer',
  'Windows Server', 'Active Directory', 'Microsoft 365', 'Intune', 'Endpoint', 'Infrastructure Engineer', 'Network Administrator',
  'Security Engineer', 'Security Analyst', 'Security Administrator', 'Security Operations', 'SOC Analyst', 'Cybersecurity',
  'Cyber Security', 'Information Security', 'InfoSec', 'Penetration Test', 'Pentest', 'Vulnerability', 'Incident Response',
  'Detection Engineer', 'Identity and Access', 'IAM', 'Wazuh', 'SIEM',
];
const boards = [
  ['Remotive', 'remotive'], ['Himalayas', 'himalayas'], ['We Work Remotely', 'weworkremotely'],
  ['RemoteOK', 'remoteok'], ['Hacker News "Who is hiring?"', 'hackernews'],
];

// 1. title_filter.positive
const tf = lines.findIndex((l) => /^title_filter:\s*(#.*)?$/.test(l));
if (tf < 0) throw new Error('title_filter: not found in ' + file);
let pos = -1;
for (let i = tf + 1; i < lines.length; i++) {
  if (/^\S/.test(lines[i]) && !/^#/.test(lines[i])) break;
  if (/^  positive:\s*(#.*)?$/.test(lines[i])) { pos = i; break; }
}
if (pos < 0) throw new Error('title_filter.positive block list not found');
let indent = '    ';
for (let i = pos + 1; i < lines.length; i++) {
  const m = lines[i].match(/^(\s+)- /);
  if (m) { indent = m[1]; break; }
  if (/^\S/.test(lines[i]) && !/^#/.test(lines[i])) break;
}
const have = new Set(((doc.title_filter || {}).positive || []).map((s) => String(s).toLowerCase()));
const newTitles = titles.filter((t) => !have.has(t.toLowerCase()));
lines.splice(pos + 1, 0, ...newTitles.map((t) => `${indent}- ${JSON.stringify(t)}`));

// 2. job_boards
const haveProv = new Set((Array.isArray(doc.job_boards) ? doc.job_boards : []).map((b) => b && b.provider));
const newBoards = boards.filter(([, p]) => !haveProv.has(p));
const boardLines = newBoards.flatMap(([n, p]) => [`  - name: ${JSON.stringify(n)}`, `    provider: ${p}`, '    enabled: true']);
let jb = lines.findIndex((l) => /^job_boards:/.test(l));
if (newBoards.length) {
  if (jb < 0) lines.push('', 'job_boards:', ...boardLines);
  else { lines[jb] = 'job_boards:'; lines.splice(jb + 1, 0, ...boardLines); }
}

// 3. employment_type_filter
let out = lines.join('\n');
if (!out.endsWith('\n')) out += '\n';
let etf = false;
if (!doc.employment_type_filter) {
  out += '\n# Gig focus: keep contract and part-time postings (unknown type still passes)\nemployment_type_filter:\n  allow: [contract, part_time]\n  include_unknown: true\n';
  etf = true;
}

const check = yaml.load(out);
if (!check.employment_type_filter || !Array.isArray(check.job_boards) || !check.title_filter.positive.length) throw new Error('validation failed, nothing written');
fs.copyFileSync(file, file + '.bak-gig-' + new Date().toISOString().replace(/[:.]/g, '-'));
fs.writeFileSync(file, out);

// 4. profile note
const prof = path.join(root, 'modes', '_profile.md');
let pnote = 'modes/_profile.md not found, skipped';
if (fs.existsSync(prof)) {
  const t = fs.readFileSync(prof, 'utf8');
  if (t.includes('<!-- gig-setup -->')) pnote = 'profile note already present';
  else {
    fs.copyFileSync(prof, prof + '.bak-gig');
    fs.appendFileSync(prof, '\n\n<!-- gig-setup -->\n## Gig / contract targeting\n\nAlso target contract, freelance and part-time engagements (remote preferred), not only full-time roles. Role families, all equally in scope with Linux systems administration:\n- Windows systems administration (Windows Server, Active Directory, Microsoft 365, Intune, endpoint management)\n- Security work (SOC / detection engineering, SIEM/Wazuh, vulnerability management, incident response, hardening, penetration testing)\n- Infrastructure and homelab-grade operations (Proxmox, Docker, networking)\nScore fit on these families and on engagement type: short-term contract or freelance scores higher than a permanent role.\n');
    pnote = 'profile note appended';
  }
}
console.log(`GIG_OK titles+${newTitles.length} boards+${newBoards.length} employment_type_filter ${etf ? 'added' : 'already present'}; ${pnote}`);
