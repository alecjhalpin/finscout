// Renders design/icon.svg to the app icon. Usage: node scripts/make_icon.cjs
const { chromium } = require('playwright'); const fs = require('fs'); const path = require('path');
(async () => {
  const root = path.join(__dirname, '..');
  const b = await chromium.launch(); const p = await b.newPage({ viewport: { width: 1024, height: 1024 } });
  await p.setContent(`<style>*{margin:0}svg{display:block}</style>${fs.readFileSync(path.join(root, 'design/icon.svg'))}`);
  await p.screenshot({ path: path.join(root, 'FinScout/Assets.xcassets/AppIcon.appiconset/icon.png') });
  await b.close();
})();
