// Prints only gradle task names and seconds from a gradle --profile report (nothing from the code).
const fs = require('fs');
const h = fs.readFileSync(process.argv[2], 'utf8').replace(/<[^>]+>/g, '|').replace(/\s+/g, ' ').replace(/(\s*\|\s*)+/g, '|');
const sec = (t) => { let s = 0; for (const m of t.matchAll(/([\d.]+)(h|m|s)/g)) s += +m[1] * ({ h: 3600, m: 60, s: 1 })[m[2]]; return s; };
for (const k of ['Total Build Time', 'Startup', 'Settings and buildSrc', 'Loading Projects', 'Configuring Projects', 'Artifact Transforms', 'Task Execution']) {
  const i = h.indexOf('|' + k + '|');
  if (i >= 0) console.log('PROFILE ' + k + ' ' + sec(h.slice(i + k.length + 2).split('|')[0]).toFixed(1) + 's');
}
const seen = new Map();
for (const m of h.matchAll(/\|(:[\w:-]+)\|([\dhms.]+)\|([A-Z-]*)/g)) { const v = sec(m[2]); if (!seen.has(m[1]) || seen.get(m[1])[0] < v) seen.set(m[1], [v, m[3]]); }
for (const [n, [v, r]] of [...seen].sort((a, b) => b[1][0] - a[1][0]).slice(0, 20)) console.log('PROFILE ' + v.toFixed(1).padStart(6) + 's ' + n + ' ' + r);
