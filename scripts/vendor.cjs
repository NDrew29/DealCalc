const fs = require('node:fs');
const path = require('node:path');
fs.mkdirSync('dist/vendor', {recursive: true});
// The package's default entry is CommonJS (module.exports), not a browser script.
// Use its script-tag/UMD build so it works without Node's module global.
const runtimeRoot = path.dirname(require.resolve('fengari-web/package.json'));
fs.copyFileSync(path.join(runtimeRoot, 'dist/fengari-web.js'), 'dist/vendor/fengari-web.js');
fs.rmSync('dist/vendor/fengari-web.bundle.js', {force: true});
for (const pkg of ['fengari-web', 'fengari', 'fengari-interop']) {
  const root = path.dirname(require.resolve(pkg + '/package.json'));
  fs.copyFileSync(path.join(root, 'LICENSE'), `dist/vendor/${pkg}-LICENSE.txt`);
}
fs.writeFileSync('dist/calculator.lua', fs.readFileSync('src/finance.lua', 'utf8') + '\n' + fs.readFileSync('src/app.lua', 'utf8'));
console.log('Bundled Lua calculator and browser runtime.');
