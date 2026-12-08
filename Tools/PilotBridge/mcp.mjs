#!/usr/bin/env node
// Stdio MCP server that Claude Code launches. Each browser tool call is forwarded to the
// bridge (bridge.mjs), which hands it to the Safari extension and waits for the result.
import { createInterface } from 'node:readline';
import { redact } from './redact.mjs';
const PORT = process.env.PILOT_PORT || '47823';
const TASK = process.env.PILOT_TASK || '';

const obj = (props = {}, required = []) => ({ type: 'object', properties: props, required });
const TOOLS = [
  { name: 'read_page', description: 'Get the page URL, title, visible text (truncated) and interactive elements in the viewport (all=true: whole page), each with an id usable by click/type/hover. Includes controls inside open shadow DOM.', inputSchema: obj({ all: { type: 'boolean' } }) },
  { name: 'screenshot', description: 'Screenshot of the visible part of the page. Coordinates in it are CSS pixels usable by click {x,y} (unless the result says it is scaled).', inputSchema: obj() },
  { name: 'click', description: 'Click an element by id from read_page, or at x,y from the latest screenshot. A click that submits, sends, pays, posts, deletes or similar shows the user an Approve/Deny card on the page and waits up to 45 s for their click; if they deny, do not retry.', inputSchema: obj({ id: { type: 'integer' }, x: { type: 'number' }, y: { type: 'number' } }) },
  { name: 'type', description: 'Type text into an input/textarea/editable element (by id, or the focused element).', inputSchema: obj({ id: { type: 'integer' }, text: { type: 'string' }, clear: { type: 'boolean' }, submit: { type: 'boolean' } }, ['text']) },
  { name: 'key', description: 'Press a key on the focused element: Enter, Escape, Tab, ArrowDown, Backspace, etc. Enter that would submit a form or send a message waits for the user to approve on the page.', inputSchema: obj({ key: { type: 'string' } }, ['key']) },
  { name: 'scroll', description: 'Scroll the page (or element id) up/down by screens (default 0.8).', inputSchema: obj({ direction: { type: 'string', enum: ['up', 'down'] }, amount: { type: 'number' }, to: { type: 'string', enum: ['top', 'bottom'] }, id: { type: 'integer' }, x: { type: 'number' }, y: { type: 'number' } }) },
  { name: 'find', description: 'Find an element by its visible text or aria-label anywhere on the page (even off-screen), scroll it into view and return its id and coordinates.', inputSchema: obj({ text: { type: 'string' }, index: { type: 'integer', description: 'Which match, default 0' } }, ['text']) },
  { name: 'set_status', description: 'Show the user, in the Safari panel, what this Claude Code session is working on: a short task title and the current step. Call it when a browser task starts and whenever the step changes (e.g. title "Flywheel traineeship application", step "Filling the 9 questions"). Cheap; does not use the browser.', inputSchema: obj({ title: { type: 'string' }, step: { type: 'string' } }, ['title']) },
  { name: 'read_form', description: 'List every form field on the whole page (on- and off-screen) in order: id, type, the question text, required, options (select/radio/checkbox with [x] for checked), hints like word limits, and the current value. Also lists submit-type buttons. Use this instead of scrolling with read_page on forms.', inputSchema: obj() },
  { name: 'fill_form', description: 'Fill many fields in one call and read them back. fields: [{field, value}] where field is an id from read_form or a few words of the question. value: text; an option label for select/radio; a list of labels for checkbox groups; true/false for a single checkbox; a list of strings for tag inputs (each typed + Enter). Never presses submit; returns ok/CHECK/FAIL per field and the required fields still empty.', inputSchema: obj({ fields: { type: 'array', items: { type: 'object', properties: { field: { type: ['string', 'integer'] }, value: {} }, required: ['field', 'value'] } } }, ['fields']) },
  { name: 'page_text', description: 'Full text of the page (read_page truncates to 6000 chars). Use offset/limit to page through long pages.', inputSchema: obj({ offset: { type: 'integer' }, limit: { type: 'integer' } }) },
  { name: 'hover', description: 'Move the mouse over an element (by id) or x,y, to open hover menus or tooltips.', inputSchema: obj({ id: { type: 'integer' }, x: { type: 'number' }, y: { type: 'number' } }) },
  { name: 'list_tabs', description: 'List open Safari tabs with their ids; * marks the tab the tools act on.', inputSchema: obj() },
  { name: 'switch_tab', description: 'Make another tab (id from list_tabs) the active one that the tools act on.', inputSchema: obj({ tab_id: { type: 'integer' } }, ['tab_id']) },
  { name: 'new_tab', description: 'Open a new tab (optionally at a URL) and act on it.', inputSchema: obj({ url: { type: 'string' } }) },
  { name: 'navigate', description: 'Go to a URL in the current tab, or "back" / "forward".', inputSchema: obj({ url: { type: 'string' } }, ['url']) },
  { name: 'close_tab', description: 'Close a tab you opened and no longer need (default: the current tool tab). Refuses tabs marked for the user.', inputSchema: obj({ tab_id: { type: 'integer' } }) },
  { name: 'mark_for_user', description: 'Mark a tab as a step for the user (e.g. "Sign in", "Click Submit Application"). Steps are numbered in the order you mark them (title 👉1, 👉2…), so mark them in the order the user should do them. The page shows "Your step N of M" with a Done button that takes the user to the next step. Use for every hand-off.', inputSchema: obj({ note: { type: 'string' }, tab_id: { type: 'integer' } }, ['note']) },
  { name: 'clear_mark', description: 'Remove the 👉 user mark from a tab.', inputSchema: obj({ tab_id: { type: 'integer' } }) },
  { name: 'wait_for', description: 'Wait until text (or a CSS selector) appears on the page, or disappears with gone=true. Timeout in seconds, default 10, max 30.', inputSchema: obj({ text: { type: 'string' }, selector: { type: 'string' }, gone: { type: 'boolean' }, timeout: { type: 'number' } }) },
  { name: 'wait', description: 'Wait for the page to update.', inputSchema: obj({ seconds: { type: 'number' } }, ['seconds']) },
  { name: 'upload_file', description: 'Attach local file(s) to a file upload on the page, without the native file picker. path: absolute path (or ~/...) on this Mac; paths: several files. id: the file input, or the upload button/drop zone near it (from read_page); omit if the page has a single file input. selector: a CSS selector instead of id. Max 25 MB per file.', inputSchema: obj({ path: { type: 'string' }, paths: { type: 'array', items: { type: 'string' } }, id: { type: 'integer' }, selector: { type: 'string' } }) }
];

TOOLS.push(
  { name: 'tell_user', description: 'Post a message to the user in the ShieldPilot panel in Safari. They are often looking at Safari, not the terminal: use it for questions, progress and the hand-off summary (numbered steps). Keep it short; also say it in your normal reply.', inputSchema: obj({ text: { type: 'string' } }, ['text']) },
  { name: 'check_messages', description: 'Read messages the user typed to you in the ShieldPilot panel in Safari.', inputSchema: obj() },
  { name: 'release', description: 'End your turn with the browser so other agents can use it. Call this when you finish a stretch of browser work.', inputSchema: obj() },
  { name: 'browser_status', description: 'Show which agent holds the browser, who is waiting, and each agent\'s tab.', inputSchema: obj() });
// Every tool accepts agent (who you are; each agent gets its own tab and a turn in the queue) and priority.
for (const t of TOOLS) Object.assign(t.inputSchema.properties, {
  agent: { type: 'string', description: 'Your agent name (e.g. "contra"). Agents share one browser and take turns; omit if you are the only one.' },
  priority: { type: 'string', enum: ['high', 'normal', 'low'], description: 'How urgently you need the browser (default normal).' } });
const CHANNEL = process.env.PILOT_CHANNEL === '1'; // live push via Claude Code channels
const chatOp = (body) => fetch('http://127.0.0.1:' + PORT + '/internal/chat', { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(body) }).then((r) => r.json());
const fmtMsgs = (msgs) => msgs.map((m) => '- ' + JSON.stringify(m.text) + (m.tab && m.tab.title ? ' (sent from tab ' + JSON.stringify(m.tab.title) + ')' : '')).join('\n');
const send = (m) => process.stdout.write(JSON.stringify(m) + '\n');
const rl = createInterface({ input: process.stdin });
rl.on('line', async (line) => {
  let msg; try { msg = JSON.parse(line); } catch { return; }
  const { id, method, params } = msg;
  if (id === undefined) return; // notification
  if (method === 'initialize') {
    if (CHANNEL) setTimeout(channelLoop, 500);
    return send({ jsonrpc: '2.0', id, result: { protocolVersion: params?.protocolVersion || '2025-06-18',
      capabilities: { tools: {}, ...(CHANNEL ? { experimental: { 'claude/channel': {} } } : {}) },
      serverInfo: { name: 'browser', version: '1.0' },
      instructions: 'The user also talks to you from the ShieldPilot panel in Safari. Their panel messages arrive' + (CHANNEL ? ' as <channel source="safari"> blocks' : ' appended to browser tool results, or via check_messages') + '. Answer them with tell_user (they read the panel, not the terminal), and in your normal reply. Keep the panel informed with set_status (task title + current step) when a browser task starts and when the step changes.' } });
  }
  if (method === 'tools/list') return send({ jsonrpc: '2.0', id, result: { tools: TOOLS } });
  if (method === 'tools/call') {
    if (params.name === 'set_status') {
      try { await chatOp({ op: 'status', title: String(params.arguments?.title || ''), step: String(params.arguments?.step || '') }); return send({ jsonrpc: '2.0', id, result: { content: [{ type: 'text', text: 'Status shown in the Safari panel.' }] } }); }
      catch (e) { return send({ jsonrpc: '2.0', id, result: { content: [{ type: 'text', text: 'Bridge error: ' + e.message }], isError: true } }); }
    }
    if (params.name === 'tell_user' || params.name === 'check_messages') {
      try {
        if (params.name === 'tell_user') { await chatOp({ op: 'say', text: String(params.arguments?.text || '') }); return send({ jsonrpc: '2.0', id, result: { content: [{ type: 'text', text: 'Shown in the Safari panel.' }] } }); }
        const { msgs } = await chatOp({ op: 'take' });
        return send({ jsonrpc: '2.0', id, result: { content: [{ type: 'text', text: msgs.length ? 'Messages from the user in the Safari panel:\n' + fmtMsgs(msgs) : 'No new messages.' }] } });
      } catch (e) { return send({ jsonrpc: '2.0', id, result: { content: [{ type: 'text', text: 'Bridge error: ' + e.message }], isError: true } }); }
    }
    try {
      const r = await fetch('http://127.0.0.1:' + PORT + '/internal/tool', {
        method: 'POST', headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ task: TASK, name: params.name, input: params.arguments || {} })
      });
      const out = await r.json();
      // out.content is Anthropic-style blocks; convert to MCP content.
      const content = (Array.isArray(out.content) ? out.content : [{ type: 'text', text: String(out.content ?? '') }]).map((b) =>
        b.type === 'image' ? { type: 'image', data: b.source.data, mimeType: b.source.media_type } : { type: 'text', text: redact(b.text ?? String(b)) });
      if (!CHANNEL) { // hand over panel messages with the next browser action
        const { msgs } = await chatOp({ op: 'take' }).catch(() => ({ msgs: [] }));
        if (msgs.length) content.push({ type: 'text', text: '📨 The user wrote to you in the Safari panel (reply with tell_user):\n' + fmtMsgs(msgs) });
      }
      return send({ jsonrpc: '2.0', id, result: { content, isError: !!out.isError } });
    } catch (e) {
      return send({ jsonrpc: '2.0', id, result: { content: [{ type: 'text', text: 'Bridge error: ' + e.message }], isError: true } });
    }
  }
  if (method === 'ping') return send({ jsonrpc: '2.0', id, result: {} });
  send({ jsonrpc: '2.0', id, error: { code: -32601, message: 'Method not found' } });
});

async function channelLoop() {
  for (;;) {
    try {
      const { msgs } = await chatOp({ op: 'wait' });
      for (const m of msgs || []) send({ jsonrpc: '2.0', method: 'notifications/claude/channel', params: { content: m.text, meta: { source: 'safari', ...(m.tab?.title ? { tab: String(m.tab.title).slice(0, 80) } : {}), ...(m.tab?.id != null ? { tab_id: String(m.tab.id) } : {}) } } });
    } catch { await new Promise((r) => setTimeout(r, 3000)); }
  }
}
