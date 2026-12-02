#!/usr/bin/env node
// Drive the Safari tab that has ShieldPilot "Remote: on":  node safari.mjs <tool> '<json input>'
// e.g. node safari.mjs read_page   |   node safari.mjs click '{"id":12}'   |   node safari.mjs screenshot out.jpg
import { writeFileSync } from 'node:fs';
const [name, arg] = process.argv.slice(2);
if (!name) { console.error('usage: safari.mjs <read_page|screenshot [file]|click|type|key|scroll|find|page_text|navigate|wait> [json]'); process.exit(2); }
const input = name === 'screenshot' ? {} : (arg ? JSON.parse(arg) : {});
const r = await fetch('http://127.0.0.1:' + (process.env.PILOT_PORT || 47823) + '/internal/tool', { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ task: 'remote', name, input }) });
const out = await r.json();
const blocks = Array.isArray(out.content) ? out.content : [{ type: 'text', text: String(out.content) }];
for (const b of blocks) {
  if (b.type === 'image') { const f = arg || 'safari-shot.jpg'; writeFileSync(f, Buffer.from(b.source.data, 'base64')); console.log('saved ' + f); }
  else console.log(b.text);
}
process.exit(out.isError ? 1 : 0);
