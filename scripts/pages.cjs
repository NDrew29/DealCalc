const fs = require('node:fs');

// GitHub Pages branch publishing supports /docs. Keep it identical to dist/.
fs.rmSync('docs', { recursive: true, force: true });
fs.cpSync('dist', 'docs', { recursive: true });
fs.writeFileSync('docs/.nojekyll', '');
console.log('Prepared docs/ for GitHub Pages.');
