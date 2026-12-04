/**
 * FreeScout, as a provider of the tracker family (@webship.co/workspace-tracker): the conversations of a mailbox of a
 * FreeScout site THIS WORKSPACE BUILDS, as the person's own user. FreeScout's API is a paid module, which this plugin
 * does not use, so the provider works through the site's tool (cmd-tools-freescout-cli.sh <site> --work <verb> --input
 * <file>), which runs the plugin's freescout-site.php with FreeScout's own application and models in the site's web
 * container. The input (the user's email address and password, and what to do) is a JSON file only this user reads,
 * removed once read; no password is ever on a command line. FreeScout's hasher checks the password on every call, and
 * FreeScout's own policies refuse what the user may not see or change. A site this workspace did not build cannot be
 * worked: it has no such tool.
 *
 * A scope is a mailbox, by its name ("Webship Support"); an item is a conversation, by its number ("6"), the same on
 * the whole site.
 *
 * Reads: the open conversations of the mailbox (active and pending), mine (assigned to the user), assigned to someone,
 * and a search (the subject, or the number); one conversation with its thread: the customer's messages, the users'
 * replies and the notes. An item's state is its status (active, pending, closed, spam).
 *
 * Standing: an administrator of the help desk is an owner, another user a member, a customer (who may be anyone who
 * writes in) outside, so the base keeps a customer's conversation analyze-only unless a person confirms by name.
 *
 * Writes, which the base offers only with writes on, each after a person's click: a comment is a NOTE (seen by the
 * users only, never mailed to the customer), a status, an assignee, and a new conversation in the mailbox.
 */

import crypto from 'crypto';
import fs from 'fs';
import os from 'os';
import path from 'path';
import type { PluginApi } from '@webship.co/workspace-plugin-api';
import type { Person, TrackerItem, TrackerItemFull, TrackerProvider, TrackerScope, WriteResult } from '@webship.co/workspace-tracker';

/** A conversation: its number, with or without "#". */
export const ITEM_RE = /^#?([1-9][0-9]{0,9})$/;
/** A mailbox's name, as a scope. */
const NAME_RE = /^[^\u0000-\u001f\u007f]{1,128}$/;
/** A site of this workspace: its folder and its project ("dev/helpdesk"). */
export const SITE_RE = /^([a-z0-9][a-z0-9_-]*)\/([a-z0-9][a-z0-9-]{0,39})$/;
/** How long the user and a mailbox's people are kept before they are asked again. */
const KEEP_MS = 5 * 60 * 1000;
/** FreeScout's statuses of a conversation. */
const STATUSES = ['active', 'pending', 'closed', 'spam'];

const configured = (v: unknown) => { const s = String(v == null ? '' : v).trim(); return s && s !== 'CHANGE_ME' ? s : ''; };

/** How a conversation's status reads: active is open, pending is work going on, closed and spam are done. */
export function stateClassOf(status: unknown): TrackerItem['stateClass'] {
  const s = String(status || '').toLowerCase();
  if (!s) return undefined;
  if (s === 'closed' || s === 'spam') return 'done';
  return s === 'pending' ? 'doing' : 'open';
}

/** A person of the site's answer, as the base reads one. */
export function personOf(p: any): Person {
  if (!p || !p.name) return { name: 'unknown', association: 'unknown' };
  const s = String(p.standing || '');
  return { name: String(p.name), association: s === 'owner' || s === 'member' || s === 'outside' ? s : 'unknown' };
}

/** A conversation of the site's answer, as the base reads an item. */
export function itemOf(c: any, base: string): TrackerItem {
  const assignee = c && c.assignee && c.assignee.name ? String(c.assignee.name) : '';
  return {
    id: String(c.number),
    title: String(c.subject || ''),
    url: `${base}/conversation/${encodeURIComponent(String(c.id))}`,
    state: String(c.status || ''),
    stateClass: stateClassOf(c.status),
    assignees: assignee ? [assignee] : [],
    labels: [],
    ...(c.mailbox ? { column: String(c.mailbox) } : {}),
    updated: c.updated ? String(c.updated) : undefined,
  };
}

/** The last line of JSON of the tool's answer: what the site said. */
export function answerOf(stdout: string): any | null {
  const lines = String(stdout || '').replace(/\r/g, '').split('\n').map((l) => l.trim()).filter((l) => l.startsWith('{'));
  for (let i = lines.length - 1; i >= 0; i--) {
    try { return JSON.parse(lines[i]); } catch (_) { /* the next one up */ }
  }
  return null;
}

export function freescoutTracker(api: PluginApi): TrackerProvider {
  const lib = api.lib;
  const settings = () => api.settings.read() || {};
  const site = () => configured(settings().site);
  const base = () => configured(settings().url).replace(/\/+$/, '');
  const username = () => configured(settings().username);
  const password = () => configured(settings().password);

  // Who is asking: the site and the user, so that what is kept follows a change of either.
  const asker = () => crypto.createHash('sha1').update(`${site()}\n${username()}\n${password()}`).digest('hex').slice(0, 12);

  /** One call of the site's tool: the input in a file only this user reads, which the tool removes (and this, after). */
  async function work(verb: string, payload: Record<string, unknown> = {}): Promise<any> {
    const m = SITE_RE.exec(site());
    if (!m) throw new Error(`no site of this workspace in ${api.settings.file} (site: <folder>/<project>, set by the site's tool --connect)`);
    const [, folder, project] = m;
    const tool = path.join(lib.ROOT, folder, 'cmd-tools-freescout-cli.sh');
    if (!fs.existsSync(tool)) throw new Error(`${folder}/cmd-tools-freescout-cli.sh is not there: is the FreeScout plugin installed for ${folder}?`);
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'ws-freescout-'));
    const input = path.join(dir, 'input.json');
    try {
      fs.writeFileSync(input, JSON.stringify({ ...payload, email: username(), password: password() }), { mode: 0o600 });
      const r = await lib.run('bash', [tool, project, '--work', verb, '--input', input], path.join(lib.ROOT, folder), { timeoutMs: 90 * 1000, env: process.env });
      const data = answerOf(String(r.stdout || ''));
      if (!data) throw new Error(`FreeScout did not answer ${verb}${r.stderr ? `: ${lib.cliError(String(r.stderr))}` : ''}`);
      if (data.ok === false) throw new Error(`FreeScout refused: ${String(data.error || 'no reason given').slice(0, 300)}`);
      return data;
    } finally { fs.rmSync(dir, { recursive: true, force: true }); }
  }

  const kept = new Map<string, { at: number; value: unknown }>();
  async function keep<T>(what: string, make: () => Promise<T>): Promise<T> {
    const key = `${asker()}:${what}`;
    const hit = kept.get(key);
    if (hit && Date.now() - hit.at < KEEP_MS) return hit.value as T;
    const value = await make();
    kept.set(key, { at: Date.now(), value });
    return value;
  }
  const me = () => keep('me', async () => (await work('who')).user as { name: string; email: string });
  const usersOf = (scope: TrackerScope) => keep(`users:${scope.id}`, async () => ((await work('users-of', { mailbox: scope.id })).users || []) as any[]);

  const failed = (e: unknown): WriteResult => ({ ok: false, error: String((e as Error).message || e) });
  const number = (id: string) => {
    const m = ITEM_RE.exec(String(id || '').trim());
    if (!m) throw new Error(`not a conversation: ${id}`);
    return m[1];
  };
  /** The conversation behind an id, checked to be in the scope's mailbox. */
  async function conversationIn(scope: TrackerScope, id: string): Promise<any> {
    const c = (await work('conversation', { number: number(id) })).conversation;
    if (!c || String(c.mailbox) !== scope.id) throw new Error(`#${number(id)} is not a conversation of ${scope.id}`);
    return c;
  }
  const urlOfId = (cid: unknown) => `${base()}/conversation/${encodeURIComponent(String(cid))}`;
  /** A person by email address or name, among the users who may work the mailbox. */
  async function userNamed(scope: TrackerScope, who: string): Promise<string> {
    const w = who.trim();
    if (w.toLowerCase() === 'me') return 'me';
    const found = (await usersOf(scope)).find((u) => String(u.email).toLowerCase() === w.toLowerCase() || String(u.name).toLowerCase() === w.toLowerCase());
    if (!found) throw new Error(`${who} is not a user of ${scope.id}`);
    return String(found.email);
  }

  return {
    id: api.name,
    title: 'FreeScout',
    label: 'FREESCOUT',
    noun: { one: 'conversation', many: 'conversations' },
    capabilities: {
      views: ['open', 'mine', 'assigned', 'query'],
      comment: true, worklog: false, transition: true, labels: false, assign: true, create: true,
      request: 'none',
    },
    idPattern: ITEM_RE,
    tokenVariables: ['FREESCOUT_PASSWORD'],
    secret: () => password(),
    ready: () => (!site() ? `no site of this workspace in ${api.settings.file} (site): FreeScout's API is a paid module, so the tracker works the sites this workspace builds (the site's tool: --connect <email>)`
      : !username() || !password() ? `no user in ${api.settings.file} (username, password: the site's tool --connect <email>)` : ''),
    // A workspace project has no mailbox of its own: it remembers one, or the default is used.
    scopeOf: () => null,
    parseScope: (text) => {
      const t = String(text || '').trim();
      return NAME_RE.test(t) && site() ? { id: t, name: t, web: base() } : null;
    },
    // The number is the conversation's own on the site; its page is under its id, which the list and one item carry.
    urlOf: (_scope, id) => `${base()}/search?q=${encodeURIComponent(String(id).replace(/^#/, ''))}`,
    account: async () => { try { return (await me()).name; } catch (_) { return ''; } },
    // The mailboxes the user works in.
    scopes: async () => ((await work('mailboxes-of')).mailboxes || [])
      .filter((m: string) => NAME_RE.test(m)).map((m: string) => ({ id: m, name: m, web: base() })),

    list: async (scope, q) => {
      const limit = Math.max(1, Math.min(q.limit, 100));
      const payload: Record<string, unknown> = { mailbox: scope.id, limit, view: q.view };
      if (q.view === 'assigned') {
        if (!q.who) return [];
        payload.who = await userNamed(scope, q.who);
      }
      if (q.view === 'query') payload.text = String(q.text || '').trim();
      if (!['open', 'mine', 'assigned', 'query'].includes(String(q.view))) payload.view = 'open';
      return ((await work('conversations', payload)).conversations || []).map((c: any) => itemOf(c, base()));
    },

    get: async (scope, id) => {
      const c = await conversationIn(scope, id);
      const entries = (Array.isArray(c.entries) ? c.entries : []) as any[];
      const first = entries.find((e) => e.type === 'message');
      const rest = entries.filter((e) => e !== first && String(e.body || '').trim());
      const lastUser = entries.slice().reverse().find((e) => e.author && e.author.kind === 'user');
      const full: TrackerItemFull = {
        ...itemOf(c, base()),
        body: String(first && first.body || ''),
        author: personOf(c.customer || (first && first.author)),
        ...(lastUser ? { lastEditor: personOf(lastUser.author) } : {}),
        comments: rest.map((e) => ({
          author: personOf(e.author),
          body: `${e.type === 'note' ? '(note) ' : e.type === 'reply' ? '(reply) ' : ''}${String(e.body || '').trim()}`,
          at: String(e.created || ''),
        })),
      };
      return full;
    },

    // A comment is a note: the users see it, the customer is not mailed.
    comment: async (scope, id, markdown) => {
      try {
        const c = await conversationIn(scope, id);
        await work('note', { number: c.number, text: String(markdown || '') });
        return { ok: true, error: '', url: urlOfId(c.id) };
      } catch (e) { return failed(e); }
    },
    transitions: async (scope, id) => {
      const c = await conversationIn(scope, id);
      return STATUSES.filter((s) => s !== String(c.status || '').toLowerCase()).map((s) => ({ id: `status:${s}`, name: s }));
    },
    transition: async (scope, id, to) => {
      try {
        const m = /^status:([a-z]+)$/.exec(String(to));
        if (!m || !STATUSES.includes(m[1])) return { ok: false, error: `not a status of FreeScout: ${to}` };
        const c = await conversationIn(scope, id);
        await work('status', { number: c.number, status: m[1] });
        return { ok: true, error: '', url: urlOfId(c.id) };
      } catch (e) { return failed(e); }
    },
    assign: async (scope, id, who) => {
      try {
        const c = await conversationIn(scope, id);
        await work('assign', { number: c.number, to: await userNamed(scope, who) });
        return { ok: true, error: '', url: urlOfId(c.id) };
      } catch (e) { return failed(e); }
    },
    create: async (scope, item) => {
      try {
        const r = await work('create', { mailbox: scope.id, subject: String(item.title || ''), body: String(item.body || item.title || '') });
        const n = String(r.number || '');
        return n ? { ok: true, error: '', url: `${base()}/search?q=${encodeURIComponent(n)}`, id: n } : { ok: false, error: 'FreeScout made no conversation (its answer had no number)' };
      } catch (e) { return failed(e); }
    },
  };
}
