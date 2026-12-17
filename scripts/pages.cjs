const fs = require('node:fs');

// GitHub Pages branch publishing supports /docs. Keep it identical to dist/.
const cname = fs.existsSync('docs/CNAME') ? fs.readFileSync('docs/CNAME') : null;
fs.rmSync('docs', { recursive: true, force: true });
fs.cpSync('dist', 'docs', { recursive: true });
fs.writeFileSync('docs/.nojekyll', '');
if (cname) fs.writeFileSync('docs/CNAME', cname);
console.log('Prepared docs/ for GitHub Pages.');

