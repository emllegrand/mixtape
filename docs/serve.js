// Small local server to look at the logo drafts and the mockups:
//   node docs/serve.js
// then http://localhost:8765 in a browser.
const http = require('http');
const fs = require('fs');
const path = require('path');

const port = Number(process.env.PORT || 8765);
const root = __dirname;
const types = {
  '.html': 'text/html; charset=utf-8',
  '.svg': 'image/svg+xml',
  '.png': 'image/png',
  '.webp': 'image/webp',
  '.jpg': 'image/jpeg',
  '.mp4': 'video/mp4',
  '.css': 'text/css; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
};
const pages = ['mockups/social-banner', 'mockups/site-definition', 'mockups/site-features', 'mockups/home-no-player', 'mockups/home-sections', 'mockups/home-gap', 'mockups/add', 'mockups/whats-new', 'mockups/queue', 'mockups/tutorial', 'mockups/launch', 'mockups/collection', 'mockups/hidden', 'mockups/home', 'mockups/featured', 'mockups', 'logos'];

http.createServer((request, response) => {
  let wanted = decodeURIComponent(request.url.split('?')[0]);
  if (wanted === '/') {
    const links = pages.map((p) => `<li><a href="/${p}/">${p}</a></li>`).join('');
    response.writeHead(200, { 'Content-Type': types['.html'] });
    response.end(`<!doctype html><meta charset="utf-8"><title>Mixtape</title><body style="font:18px system-ui;padding:40px"><h1>Mixtape</h1><ul>${links}</ul>`);
    return;
  }
  if (wanted.endsWith('/')) wanted += 'index.html';
  const file = path.normalize(path.join(root, wanted));
  // Nothing outside the docs folder, and only known types.
  if (!file.startsWith(root + path.sep) || !types[path.extname(file)]) {
    response.writeHead(404, { 'Content-Type': 'text/plain; charset=utf-8' });
    response.end('Not found');
    return;
  }
  fs.readFile(file, (error, data) => {
    if (error) {
      response.writeHead(404, { 'Content-Type': 'text/plain; charset=utf-8' });
      response.end('Not found');
      return;
    }
    response.writeHead(200, { 'Content-Type': types[path.extname(file)] });
    response.end(data);
  });
}).listen(port, () => console.log(`Mixtape: http://localhost:${port}`));
