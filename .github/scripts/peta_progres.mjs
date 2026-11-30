// Menggambar "Peta Progres" (diagram Mermaid) dari daftar PR dan Issue.
// Pemakaian: node peta_progres.mjs prs.json issues.json > body.md
// prs.json / issues.json = keluaran `gh api` (lihat .github/workflows/peta-progres.yml).
import { readFileSync } from 'node:fs';

const [prsFile, issuesFile] = process.argv.slice(2);
const prs = JSON.parse(readFileSync(prsFile, 'utf8')).sort((a, b) => a.number - b.number);
const issues = JSON.parse(readFileSync(issuesFile, 'utf8'))
  .filter((i) => !i.labels.includes('peta-progres'))
  .sort((a, b) => a.number - b.number);

// Mermaid: hindari tanda kutip dan karakter yang dianggap sintaks.
const clean = (s) => s.replace(/["`]/g, "'").replace(/[<>{}[\]]/g, '').slice(0, 48);
const statusOf = (pr) => (pr.merged ? 'merged' : pr.state === 'open' ? 'open' : 'closed');
const icon = { merged: '✅ merged', open: '🟡 menunggu review', closed: '⚪ ditutup' };

const closesOf = (pr) =>
  [...(pr.body ?? '').matchAll(/(?:close[sd]?|fix(?:e[sd])?|resolve[sd]?)\s+#(\d+)/gi)].map((m) => Number(m[1]));

const byHead = new Map(prs.filter((p) => statusOf(p) !== 'closed').map((p) => [p.head, p]));
const lines = ['flowchart LR', '  main[("main")]'];

for (const pr of prs) {
  const st = statusOf(pr);
  const uat = pr.labels.includes('uat') ? ' · 🧪 UAT' : '';
  lines.push(`  pr${pr.number}["PR ${pr.number}: ${clean(pr.title)}<br/>${icon[st]}${uat}"]:::${st}`);
  const parent = pr.base === 'main' ? null : byHead.get(pr.base);
  if (parent) {
    lines.push(`  pr${parent.number} --> pr${pr.number}`);
  } else if (st === 'merged') {
    lines.push(`  pr${pr.number} --> main`);
  } else {
    lines.push(`  main -.-> pr${pr.number}`);
  }
  for (const n of closesOf(pr)) {
    const issue = issues.find((i) => i.number === n);
    if (issue) lines.push(`  i${n}(["Issue ${n}"]):::issue -. ditutup oleh .-> pr${pr.number}`);
  }
}

lines.push(
  '  classDef merged fill:#d1fadf,stroke:#12b76a,color:#054f31',
  '  classDef open fill:#fef0c7,stroke:#f79009,color:#7a2e0e',
  '  classDef closed fill:#f2f4f7,stroke:#98a2b3,color:#475467',
  '  classDef issue fill:#eef4ff,stroke:#6172f3,color:#2d3282',
);

const linked = new Set(prs.flatMap(closesOf));
const waiting = issues.filter((i) => i.state === 'open' && !linked.has(i.number));
const openPrs = prs.filter((p) => statusOf(p) === 'open');

const now = new Date().toLocaleString('id-ID', { timeZone: 'Asia/Jakarta', dateStyle: 'medium', timeStyle: 'short' });
const out = [
  '> Diperbarui otomatis oleh workflow **Peta Progres** setiap ada PR dibuka, di-merge, atau ditutup. Jangan diedit manual.',
  '',
  `Terakhir diperbarui: ${now} WIB`,
  '',
  '```mermaid',
  ...lines,
  '```',
  '',
  'Panah penuh antar-PR = PR dibangun di atas PR lain (merge PR induk lebih dulu). Panah putus-putus dari `main` = PR yang menunggu merge.',
  '',
  `## Menunggu Anda (${openPrs.length} PR)`,
  ...(openPrs.length
    ? openPrs.map((p) => {
        const parent = p.base === 'main' ? null : byHead.get(p.base);
        const after = !parent
          ? ' — bisa langsung di-merge'
          : statusOf(parent) === 'merged'
            ? ` — #${parent.number} sudah merged; ubah base PR ini ke main`
            : ` — merge setelah #${parent.number}`;
        return `- [ ] #${p.number} ${p.title}${p.labels.includes('uat') ? ' 🧪' : ''}${after}`;
      })
    : ['- Tidak ada']),
  '',
  `## Issue terbuka yang belum dikerjakan (${waiting.length})`,
  ...(waiting.length ? waiting.map((i) => `- #${i.number} ${i.title}`) : ['- Tidak ada']),
  '',
];
process.stdout.write(out.join('\n'));
