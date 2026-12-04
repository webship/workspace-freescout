import test, { after } from 'node:test';
import assert from 'node:assert';
import fs from 'fs';
import os from 'os';
import path from 'path';

import { answerOf, freescoutTracker, itemOf, ITEM_RE, personOf, SITE_RE, stateClassOf } from '../src/lib/tracker';

// Recorded from a FreeScout 1.8.253 site with the plugin's mailboxes, users and sample conversations, through the
// plugin's freescout-site.php as the user developer (who works Webship Support, not Webship Sales): who, its mailboxes,
// the users of Webship Support, the open conversations of Webship Support, conversation 6 with its thread (the
// customer's message, the developer's reply, the owner's note, the developer's note), and conversation 5 of Webship
// Sales, which FreeScout refuses it.
const PKG = fs.existsSync(path.join(__dirname, '..', 'package.json')) ? path.join(__dirname, '..') : path.join(__dirname, '..', '..');
const FIX = path.join(PKG, 'tests', 'fixtures', 'tracker');
const fixture = (f: string) => fs.readFileSync(path.join(FIX, `${f}.json`), 'utf8').trim();
const made: string[] = [];
after(() => { for (const d of made) fs.rmSync(d, { recursive: true, force: true }); });

const PASSWORD = 'not-a-real-password-1';
const SCOPE = { id: 'Webship Support', name: 'Webship Support', web: 'https://helpdesk.ddev.site' };

/** A workspace root with the site's tool in dev/, as the plugin installs it. */
function root(): string {
  const r = fs.mkdtempSync(path.join(os.tmpdir(), 'fs-root-'));
  made.push(r);
  fs.mkdirSync(path.join(r, 'dev'));
  fs.writeFileSync(path.join(r, 'dev', 'cmd-tools-freescout-cli.sh'), '#!/usr/bin/env bash\n');
  return r;
}

interface Call { cmd: string; args: string[]; cwd: string; verb: string; input: any; inputMode: number }

/** The answer the recorded site gives to a call of the tool. */
function recorded(c: Call): string {
  switch (c.verb) {
    case 'who': return fixture('who');
    case 'mailboxes-of': return fixture('mailboxes');
    case 'users-of': return fixture('users-support');
    case 'conversations': return fixture('conversations-support-open');
    case 'conversation': return c.input.number === '6' ? fixture('conversation-6') : fixture('refused-5');
    case 'note': case 'status': return JSON.stringify({ ok: true, number: c.input.number });
    case 'assign': return JSON.stringify({ ok: true, number: c.input.number, assignee: { name: 'Owner Test', email: c.input.to } });
    case 'create': return JSON.stringify({ ok: true, number: '91' });
  }
  return JSON.stringify({ ok: false, error: `no verb ${c.verb}` });
}

function provider(settings?: Record<string, unknown>, answer: (c: Call) => string = recorded) {
  const r = root();
  const calls: Call[] = [];
  const api: any = {
    name: 'freescout',
    settings: { read: () => settings || { site: 'dev/helpdesk', url: 'https://helpdesk.ddev.site', username: 'developer@example.com', password: PASSWORD, default_scope: 'Webship Support' }, file: 'core/config/plugin.freescout.settings.yml' },
    lib: {
      ROOT: r,
      run: async (cmd: string, args: string[], cwd: string) => {
        const file = args[args.indexOf('--input') + 1];
        const c: Call = { cmd, args, cwd, verb: args[args.indexOf('--work') + 1], input: JSON.parse(fs.readFileSync(file, 'utf8')), inputMode: fs.statSync(file).mode & 0o777 };
        calls.push(c);
        // What the tool prints: the runtime's lines, then the site's one line of JSON.
        return { ok: true, code: 0, stdout: `Starting…\r\n${answer(c)}\n`, stderr: '' };
      },
      cliError: (s: string) => s,
    },
  };
  return { p: freescoutTracker(api), calls, root: r };
}

test('numbers, sites, statuses, people and the tool\'s answer', () => {
  assert.strictEqual(ITEM_RE.exec('#6')![1], '6');
  assert.ok(!ITEM_RE.test('0') && !ITEM_RE.test('6a'));
  assert.ok(SITE_RE.test('dev/helpdesk'));
  assert.ok(!SITE_RE.test('../etc/helpdesk') && !SITE_RE.test('dev/../x') && !SITE_RE.test('/dev/helpdesk'));
  assert.strictEqual(stateClassOf('active'), 'open');
  assert.strictEqual(stateClassOf('pending'), 'doing');
  assert.strictEqual(stateClassOf('closed'), 'done');
  assert.strictEqual(stateClassOf('spam'), 'done');
  assert.deepStrictEqual(personOf({ name: 'Customer Test', standing: 'outside' }), { name: 'Customer Test', association: 'outside' });
  assert.deepStrictEqual(personOf({ name: 'Owner Test', standing: 'owner' }), { name: 'Owner Test', association: 'owner' });
  assert.deepStrictEqual(personOf(null), { name: 'unknown', association: 'unknown' });
  assert.deepStrictEqual(answerOf('noise\r\n{"ok":true,"a":1}\n'), { ok: true, a: 1 });
  assert.strictEqual(answerOf('Failed to execute\n'), null);
  const c = JSON.parse(fixture('conversations-support-open')).conversations.find((x: any) => x.number === '6');
  const item = itemOf(c, 'https://helpdesk.ddev.site');
  assert.strictEqual(item.id, '6');
  assert.strictEqual(item.url, `https://helpdesk.ddev.site/conversation/${c.id}`);
  assert.strictEqual(item.stateClass, 'doing');
  assert.deepStrictEqual(item.assignees, ['Developer Test']);
  assert.strictEqual(item.column, 'Webship Support');
});

test('not ready without a site of this workspace, or without a user', () => {
  assert.match(provider({ url: 'https://x', username: 'developer@example.com', password: PASSWORD }).p.ready(), /paid module/);
  assert.match(provider({ site: 'dev/helpdesk', url: 'https://x', username: 'developer@example.com', password: 'CHANGE_ME' }).p.ready(), /no user/);
  assert.strictEqual(provider().p.ready(), '');
});

test('every call runs the site\'s tool, with the user and its password in a 0600 file, never on the command line', async () => {
  const { p, calls, root: r } = provider();
  const items = await p.list(SCOPE, { view: 'open', limit: 20 } as any);
  assert.ok(items.length >= 2);
  const c = calls[0];
  assert.strictEqual(c.cmd, 'bash');
  assert.strictEqual(c.args[0], path.join(r, 'dev', 'cmd-tools-freescout-cli.sh'));
  assert.deepStrictEqual(c.args.slice(1, 4), ['helpdesk', '--work', 'conversations']);
  assert.strictEqual(c.cwd, path.join(r, 'dev'));
  assert.strictEqual(c.inputMode, 0o600);
  assert.strictEqual(c.input.email, 'developer@example.com');
  assert.strictEqual(c.input.password, PASSWORD);
  assert.strictEqual(c.input.mailbox, 'Webship Support');
  assert.ok(!c.args.join(' ').includes(PASSWORD), 'no password on the command line');
  assert.ok(!fs.existsSync(c.args[c.args.indexOf('--input') + 1]), 'the input file is gone after the call');
});

test('the views: mine, assigned by name or address, and a search', async () => {
  const { p, calls } = provider();
  await p.list(SCOPE, { view: 'mine', limit: 10 } as any);
  assert.strictEqual(calls[0].input.view, 'mine');
  await p.list(SCOPE, { view: 'assigned', who: 'Owner Test', limit: 10 } as any);
  assert.strictEqual(calls.find((c) => c.verb === 'conversations' && c.input.view === 'assigned')!.input.who, 'owner@example.com');
  await assert.rejects(p.list(SCOPE, { view: 'assigned', who: 'nobody', limit: 10 } as any), /not a user of Webship Support/);
  await p.list(SCOPE, { view: 'query', text: ' export ', limit: 10 } as any);
  assert.strictEqual(calls.filter((c) => c.verb === 'conversations').pop()!.input.text, 'export');
});

test('one conversation: the customer\'s message, the thread with the notes marked, each author\'s standing', async () => {
  const { p } = provider();
  const t = await p.get(SCOPE, '6');
  assert.strictEqual(t.title, 'The login page does not keep the user name');
  assert.match(t.body, /After a wrong password/);
  assert.deepStrictEqual(t.author, { name: 'Customer Test', association: 'outside' });
  assert.deepStrictEqual(t.lastEditor, { name: 'Developer Test', association: 'member' });
  assert.deepStrictEqual(t.comments.map((c) => [c.author.name, c.author.association, c.body.split(')')[0]]), [
    ['Developer Test', 'member', '(reply'], ['Owner Test', 'owner', '(note'], ['Developer Test', 'member', '(note']]);
});

test('FreeScout\'s refusal, and a conversation of another mailbox, are errors', async () => {
  const { p } = provider();
  await assert.rejects(p.get(SCOPE, '5'), /FreeScout refused: #5 is not a conversation this user can open/);
  await assert.rejects(p.get({ ...SCOPE, id: 'Webship Sales' }, '6'), /not a conversation of Webship Sales/);
});

test('writes: a comment is a note, a status, an assignee, a new conversation', async () => {
  const { p, calls } = provider();
  const c = JSON.parse(fixture('conversation-6')).conversation;
  assert.deepStrictEqual(await p.comment!(SCOPE, '#6', 'Looked at it.'), { ok: true, error: '', url: `https://helpdesk.ddev.site/conversation/${c.id}` });
  assert.strictEqual(calls.find((x) => x.verb === 'note')!.input.text, 'Looked at it.');
  assert.ok(!calls.some((x) => x.verb === 'reply'), 'never a reply mailed to the customer');
  const tr = await p.transitions!(SCOPE, '6');
  assert.deepStrictEqual(tr.map((x) => x.id), ['status:active', 'status:closed', 'status:spam']);
  assert.strictEqual((await p.transition!(SCOPE, '6', 'status:closed')).ok, true);
  assert.strictEqual(calls.find((x) => x.verb === 'status')!.input.status, 'closed');
  assert.strictEqual((await p.transition!(SCOPE, '6', 'status:deleted')).ok, false);
  assert.strictEqual((await p.assign!(SCOPE, '6', 'Owner Test')).ok, true);
  assert.strictEqual(calls.find((x) => x.verb === 'assign')!.input.to, 'owner@example.com');
  assert.match((await p.assign!(SCOPE, '6', 'somebody')).error, /not a user of Webship Support/);
  const r = await p.create!(SCOPE, { title: 'Webship test', body: 'From the tracker.' });
  assert.deepStrictEqual(r, { ok: true, error: '', url: 'https://helpdesk.ddev.site/search?q=91', id: '91' });
  assert.strictEqual(calls.find((x) => x.verb === 'create')!.input.mailbox, 'Webship Support');
});

test('a refused write comes back as FreeScout said it', async () => {
  const { p } = provider(undefined, (c) => (c.verb === 'conversation' ? fixture('conversation-6') : JSON.stringify({ ok: false, error: 'FreeScout does not let this user change #6' })));
  const r = await p.transition!(SCOPE, '6', 'status:closed');
  assert.strictEqual(r.ok, false);
  assert.match(r.error, /does not let this user change #6/);
});

test('the scopes are the user\'s mailboxes; the account its name', async () => {
  const { p } = provider();
  assert.deepStrictEqual((await p.scopes!()).map((s) => s.id), ['Webship Support']);
  assert.strictEqual(await p.account!(), 'Developer Test');
});
