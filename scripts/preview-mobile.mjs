import { createReadStream } from 'node:fs';
import { stat } from 'node:fs/promises';
import { createServer, request } from 'node:http';
import { extname, resolve, sep } from 'node:path';

const [target = 'customer', port = '4300'] = process.argv.slice(2);
if (!['customer','partner','employee','admin-mobile','admin-web'].includes(target)) throw new Error('Unknown ONECARE target');
const root = target === 'admin-web' ? resolve('apps', target, 'out') : resolve('apps', target, 'build', 'web');
const types = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript', '.wasm': 'application/wasm',
  '.json': 'application/json', '.png': 'image/png', '.webp': 'image/webp', '.svg': 'image/svg+xml',
  '.ttf': 'font/ttf', '.otf': 'font/otf', '.woff': 'font/woff', '.woff2': 'font/woff2',
  '.css': 'text/css; charset=utf-8', '.txt': 'text/plain; charset=utf-8' };

createServer(async (incoming, response) => {
  try {
    const pathname = new URL(incoming.url, 'http://127.0.0.1').pathname;
    if (pathname.startsWith('/v1/')) {
      const upstream = request({
        hostname: '127.0.0.1', port: Number(process.env.ONECARE_API_PORT ?? 4100),
        path: incoming.url, method: incoming.method, headers: incoming.headers,
      }, (result) => {
        response.writeHead(result.statusCode, result.headers);
        result.pipe(response);
      });
      upstream.on('error', () => response.writeHead(502).end('Start the local ONECARE API first.'));
      response.on('close', () => upstream.destroy());
      incoming.pipe(upstream);
      return;
    }
    const file = resolve(root, '.' + decodeURIComponent(pathname === '/' ? '/index.html' : pathname));
    if (!file.startsWith(root + sep) || !(await stat(file)).isFile()) {
      response.writeHead(404).end();
      return;
    }
    response.setHeader('Content-Type', types[extname(file)] ?? 'application/octet-stream');
    response.setHeader('Cache-Control', 'no-cache');
    createReadStream(file).pipe(response);
  } catch {
    response.writeHead(404).end('Build the selected ONECARE target before running this preview.');
  }
}).listen(Number(port), '127.0.0.1', () => {
  process.stdout.write('Preview ' + target + ' at http://127.0.0.1:' + port + '\n');
});
