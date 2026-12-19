import {existsSync, mkdirSync, readFileSync, writeFileSync, copyFileSync} from 'node:fs';
import {resolve, join} from 'node:path';
import {fileURLToPath} from 'node:url';

process.chdir(fileURLToPath(new URL('.', import.meta.url)));
const source = resolve(process.argv[2] || (existsSync('app.js') ? '.' : '../build-hosted'));
const files = {
  'index.html':'text/html; charset=utf-8','app.js':'text/javascript; charset=utf-8',
  'style.css':'text/css; charset=utf-8','mark.svg':'image/svg+xml','atelier.svg':'image/svg+xml',
  'fonts/cormorant.woff2':'font/woff2','fonts/dm.woff2':'font/woff2',
  'fonts/DM-Sans-LICENSE.txt':'text/plain','fonts/Cormorant-LICENSE.txt':'text/plain'
};
const embedded = {};
for (const [name,type] of Object.entries(files)) {
  embedded['/'+name] = [type,readFileSync(join(source,name)).toString('base64')];
}
const server = readFileSync('api.mjs','utf8').replace('export async function api','async function api');
const handler = readFileSync('worker.mjs','utf8').replace("import {api} from './api.mjs';",'');
mkdirSync('dist/server',{recursive:true});
if (existsSync('.openai/hosting.json')) {
  mkdirSync('dist/.openai',{recursive:true});
  copyFileSync('.openai/hosting.json','dist/.openai/hosting.json');
}
writeFileSync('dist/server/index.js',server+'\nconst resources = '+JSON.stringify(embedded)+';\n'+handler);
console.log('Worker pronto com', Object.keys(files).length, 'recursos locais.');
