import test, { after } from 'node:test';
import assert from 'node:assert';
import fs from 'fs';
import path from 'path';
import os from 'os';
import { spawnSync } from 'child_process';

import { assistantContext, PLATFORM, COMMANDS, AGENTS, SKILLS, AI_COMMANDS, PROMPTS } from '../src/index';

// Compiled, these tests run from dist/tests, so the package root is one folder further up.
const PKG = fs.existsSync(path.join(__dirname, '..', 'package.json')) ? path.join(__dirname, '..') : path.join(__dirname, '..', '..');
const read = (f: string) => fs.readFileSync(path.join(PKG, f), 'utf8');
const pkg = JSON.parse(read('package.json'));
const manifest = pkg.workspacePlugin;
const FUN = read('scripts/functions/fun-freescout.sh');
const SITE = read('scripts/freescout-site.php');
const FUNCTIONS = path.join(PKG, 'scripts/functions/fun-freescout.sh');
const made: string[] = [];
after(() => { for (const d of made) fs.rmSync(d, { recursive: true, force: true }); });

/** A function of the builder's functions file, as written. */
const fn = (name: string) => FUN.slice(FUN.indexOf(`function ${name}()`), FUN.indexOf('\n}\n', FUN.indexOf(`function ${name}()`)) + 2);
/** A function of the site script, as written. */
const php = (name: string) => {
  const start = SITE.indexOf(`function ${name}(`);
  assert.ok(start > 0, `the site script has ${name}()`);
  return SITE.slice(start, SITE.indexOf('\n}\n', start) + 2);
};
/** A folder of its own for a test, removed after. */
const folder = () => { const d = fs.mkdtempSync(path.join(os.tmpdir(), 'freescout-')); made.push(d); return d; };
/** Run bash with the builder's functions sourced. */
const bash = (script: string, cwd: string, env: NodeJS.ProcessEnv = {}) => {
  const r = spawnSync('bash', ['-c', `source "${FUNCTIONS}"\n${script}`], { cwd, encoding: 'utf8', env: { ...process.env, ...env } });
  return { status: r.status, out: (r.stdout || '') + (r.stderr || '') };
};

test('the manifest names the platform, and every file it names ships', () => {
  assert.strictEqual(manifest.name, PLATFORM);
  const named = [...manifest.commands.files, ...manifest.scripts.functions, ...manifest.scripts.args, ...manifest.scripts.machine,
    ...manifest.ai.agents, ...manifest.ai.skills, ...manifest.ai.commands, ...manifest.ai.prompts, ...manifest.features, manifest.settingsTemplate, manifest.labels];
  for (const f of named) assert.ok(fs.existsSync(path.join(PKG, f)), `${f} is in the package`);
  for (const f of named) assert.ok(pkg.files.includes(f.split('/')[0]), `${f} is published with the package`);
  assert.deepStrictEqual(manifest.commands.files.map((f: string) => path.basename(f)), COMMANDS);
  assert.deepStrictEqual(manifest.ai.agents.map((f: string) => path.basename(f, '.md')), AGENTS);
  assert.deepStrictEqual(manifest.ai.skills.map((f: string) => path.basename(f)), SKILLS);
  assert.deepStrictEqual(manifest.ai.commands.map((f: string) => path.basename(f, '.md')), AI_COMMANDS);
  assert.deepStrictEqual(manifest.ai.prompts.map((f: string) => path.basename(f, '.md')), PROMPTS);
  assert.deepStrictEqual(manifest.commands.types, ['sites'], 'the commands go to sites folders only');
  assert.deepStrictEqual(manifest.typeActions, { freescout: ['sites', 'code'] }, 'the FREESCOUT menu on the rows of sites and code folders');
  assert.deepStrictEqual(manifest.scripts.machine.map((f: string) => path.basename(f)), ['freescout-site.php', 'site.feature']);
  assert.deepStrictEqual(manifest.features, ['features/freescout.feature', 'features/freescout-runtimes.feature']);
  assert.strictEqual(manifest.featuresSite, 'cmd-freescout-project.sh ci-freescout --install --add-users --sample-content --runtime docker', 'CI builds a site on Docker Compose for the features');
  assert.deepStrictEqual(pkg.dependencies, { '@webship.co/workspace-tracker': '^1.0.3' });
  assert.strictEqual(pkg.license, 'ISC');
  assert.ok(manifest.summary.length <= 110, 'the catalogue line shows at most 110 characters');
});

test('every command finds the workspace by itself, names its folder, and sources its args from where the installer puts them', () => {
  for (const f of manifest.commands.files) {
    const src = read(f);
    assert.match(src, /^#!\/usr\/bin\/env bash/, `${f} is a bash script`);
    assert.match(src, /WORKSPACE_SCRIPTS="\$\{WORKSPACE_SCRIPTS:-\$\(cd "\$\(dirname "\$\{BASH_SOURCE\[0\]\}"\)\/\.\.\/core\/scripts" && pwd\)\}"/, `${f} locates the tooling from its own path`);
    assert.match(src, /workspace\.__WORKSPACE__\.settings\.yml/, `${f} loads the settings of the folder it is installed into`);
    assert.match(src, /source \$\{WORKSPACE_SCRIPTS\}\/plugins\/freescout\/args\/arg-[a-z-]+\.sh \|\| exit 1 ;/, `${f} reads its arguments from the plugin's args`);
    const last = src.trim().split('\n').pop() as string;
    assert.match(FUN, new RegExp(`^function ${last.replace(/ ;$/, '')}\\(\\)`, 'm'), `${f} ends by calling a function the plugin defines`);
  }
  assert.match(read('commands/cmd-freescout-project.sh'), /^# workspace-name: FreeScout \(help desk\)$/m, 'the builder carries the name the Build list shows');
  assert.doesNotMatch(read('commands/cmd-tools-freescout-cli.sh'), /^# workspace-name:/m, 'a tool is not a builder');
});

test('every shell script parses', () => {
  for (const f of [...manifest.commands.files, ...manifest.scripts.functions, ...manifest.scripts.args]) {
    const r = spawnSync('bash', ['-n', path.join(PKG, f)], { encoding: 'utf8' });
    assert.strictEqual(r.status, 0, `${f}: ${r.stderr}`);
  }
});

const PHP = spawnSync('php', ['--version'], { encoding: 'utf8' }).status === 0;

test('the site script is PHP that parses', { skip: PHP ? false : 'no php on this machine (the workspace runs PHP in containers only); the CI runner has one' }, () => {
  const r = spawnSync('php', ['-l', path.join(PKG, 'scripts/freescout-site.php')], { encoding: 'utf8' });
  assert.strictEqual(r.status, 0, r.stdout + r.stderr);
});

test('the release is pinned: its tag fetched shallow with retries, and nothing run unless it is the pinned commit', () => {
  assert.match(FUN, /^readonly FREESCOUT_RELEASE='1\.8\.253';$/m);
  assert.match(FUN, /^readonly FREESCOUT_COMMIT='aef194057f860e882e5699f043612e1bcedfa71e';$/m);
  assert.match(FUN, /^readonly FREESCOUT_REPOSITORY='https:\/\/github\.com\/freescout-help-desk\/freescout\.git';$/m);
  const fetch = fn('freescout_fetch');
  assert.match(fetch, /git -c http\.lowSpeedLimit=1000 -c http\.lowSpeedTime=60 fetch -q --depth 1 origin tag "\$\{FREESCOUT_RELEASE\}"/, 'a stalled fetch is given up and tried again');
  assert.match(fetch, /for i in 1 2 3 4 5 ; do/);
  assert.match(fetch, /if \[ "\$\(git rev-parse HEAD\)" != "\$\{FREESCOUT_COMMIT\}" \] ; then/, 'the tag must be the pinned commit');
  const build = fn('freescout_build');
  assert.ok(build.indexOf('freescout_fetch') < build.indexOf('freescout_install'), 'fetched and checked before it is installed');
  assert.ok(build.indexOf('This plugin builds FreeScout ${FREESCOUT_RELEASE}, the release it pins') < build.indexOf('drop_database'), 'another release is refused before anything is changed');
});

test('FreeScout\'s own install steps, in order; its key never printed; its demo seeder never run', () => {
  const dir = folder();
  fs.mkdirSync(path.join(dir, 'freescout', 'storage'), { recursive: true });
  fs.mkdirSync(path.join(dir, 'workspace-freescout'));
  fs.writeFileSync(path.join(dir, 'freescout', '.env'), 'APP_KEY=\n');
  const script = [
    'account_name=webmaster ; account_pass="The.Secret-9" ; account_mail=webmaster@example.com',
    // FreeScout in the web container, as it answers: each command kept; key:generate writes a key and prints it.
    `freescout_exec() { printf '%s\\n' "$1" >> asked.txt ; case "$1" in *key:generate*) sed -i 's/^APP_KEY=.*/APP_KEY=base64:SECRETKEY/' freescout/.env ; echo 'Application key [base64:SECRETKEY] set successfully.' ;; *migrate*) echo 'Migrated: one' ;; esac ; }`,
    `freescout_site() { printf '%s\\n' "site $1" >> asked.txt ; cat > admin.json ; echo 'Administrator made.' ; }`,
    'freescout_install ; echo "install: $?"',
    '[ -f freescout/storage/.installed ] && echo "installed: marked"',
  ].join('\n');
  const r = bash(script, dir);
  assert.match(r.out, /^install: 0$/m);
  assert.match(r.out, /^installed: marked$/m);
  assert.doesNotMatch(r.out, /SECRETKEY/, 'the key key:generate prints is never shown');
  assert.doesNotMatch(r.out, /The\.Secret-9/, 'the password is never printed');
  const asked = fs.readFileSync(path.join(dir, 'asked.txt'), 'utf8').trim().split('\n');
  assert.deepStrictEqual(asked, ['php artisan key:generate --force', 'php artisan migrate --force', 'site admin', 'php artisan freescout:clear-cache', 'php artisan storage:link']);
  assert.ok(!asked.join(' ').includes('Secret'), 'no password on a command line');
  assert.ok(!asked.some((a) => /db:seed/.test(a)), 'FreeScout\'s demo seeder is not run');
  const admin = JSON.parse(fs.readFileSync(path.join(dir, 'admin.json'), 'utf8'));
  assert.deepStrictEqual([admin.email, admin.password, admin.last], ['webmaster@example.com', 'The.Secret-9', 'Workspace'], 'the administrator on the input');
  assert.match(fs.readFileSync(path.join(dir, 'workspace-freescout', 'migrate.log'), 'utf8'), /Migrated/);
});

test('FreeScout\'s .env is written only for its owner, with the site\'s address and the project\'s database', () => {
  const dir = folder();
  fs.mkdirSync(path.join(dir, 'freescout'));
  bash('freescout_write_dotenv "$PWD" https://helpdesk.ddev.site/', dir);
  const env = fs.readFileSync(path.join(dir, 'freescout', '.env'), 'utf8');
  assert.match(env, /^APP_URL=https:\/\/helpdesk\.ddev\.site$/m);
  assert.match(env, /^DB_HOST=db$/m);
  assert.match(env, /^APP_KEY=$/m, 'FreeScout\'s key:generate writes the key');
  assert.strictEqual(fs.statSync(path.join(dir, 'freescout', '.env')).mode & 0o777, 0o600);
});

test('the build refuses what it cannot do, and the runtimes it is not proven on, before anything is changed', () => {
  assert.match(read('scripts/args/arg-freescout.sh'), /choices=\['ddev', 'docker', 'podman', 'kubernetes'\]/);
  const build = fn('freescout_build');
  const removed = build.indexOf('drop_database');
  assert.match(build, /case "\$\{runtime\}" in\n\s+ddev\|docker\|podman\|kubernetes\) ;;/);
  for (const what of ['case "${runtime}" in', 'declare -f rt_claim', 'freescout_free_memory', '--add-users needs --install', '--sample-content needs --add-users']) {
    assert.ok(build.indexOf(what) > 0 && build.indexOf(what) < removed, `${what}: before anything is removed`);
  }
  assert.match(FUN, /^readonly FREESCOUT_MEMORY_MB=768;$/m);
  assert.match(FUN, /^readonly FREESCOUT_PHP='8\.3';$/m);
  assert.match(FUN, /^readonly FREESCOUT_DATABASE='mariadb:11\.4';$/m);
  assert.match(build, /ddev config --project-type=php --docroot=\$\{FREESCOUT_CODE\}\/public --php-version=\$\{FREESCOUT_PHP\} --webserver-type=apache-fpm/, 'FreeScout\'s public/ is the document root');
  assert.ok(build.indexOf('base_url="$(freescout_url)"') > build.indexOf('freescout_write_config'), 'the address is read once the runtime has given the project its port');
  assert.match(fn('freescout_write_config'), /\( cd "\$\{project_path\}" && rt_claim freescout \) \|\| return 1 ;/, 'elsewhere the plugin claims the project');
});

test('the functions carry the names the core\'s tools look for, and the default accounts', () => {
  for (const name of ['set_freescout_users', 'add_freescout_users', 'cancel_freescout_users', 'testing_configure_freescout', 'freescout_build', 'freescout_cli_tool', 'freescout_connect', 'freescout_work', 'freescout_upgrade']) {
    assert.match(FUN, new RegExp(`^function ${name}\\(\\) \\{`, 'm'), `${name} is defined`);
  }
  assert.match(FUN, /users=\(owner developer sales\);/);
  assert.match(fn('freescout_site'), /freescout_exec "php \/var\/www\/html\/\$\{FREESCOUT_FILES\}\/freescout-site\.php \$1 \/var\/www\/html\/\$\{FREESCOUT_CODE\}"/, 'the site script in the web container, on FreeScout\'s code');
  assert.doesNotMatch(FUN, /ddev stop -y/, 'ddev stop takes no -y');
  const r = bash('set_freescout_users ; freescout_json_accounts', folder());
  const accounts = JSON.parse(r.out.trim().split('\n').pop() as string);
  assert.deepStrictEqual(accounts.accounts.map((a: any) => [a.email, a.role, a.first, a.mailboxes.join('+')]), [
    ['owner@example.com', 'admin', 'Owner', 'Webship Support+Webship Sales'], ['developer@example.com', 'user', 'Developer', 'Webship Support'],
    ['sales@example.com', 'user', 'Sales', 'Webship Sales']]);
  const mailboxes = JSON.parse(bash('freescout_json_mailboxes', folder()).out.trim());
  assert.deepStrictEqual(mailboxes.mailboxes.map((m: any) => m.email), ['support@example.com', 'sales.desk@example.com'], 'no mailbox shares a user\'s address');
  const sample = JSON.parse(bash('freescout_json_sample', folder()).out.trim());
  assert.strictEqual(sample.conversations.length, 5);
  assert.deepStrictEqual([...new Set(sample.conversations.map((c: any) => c.mailbox))], ['Webship Support', 'Webship Sales']);
});

test('--connect: the user checked by FreeScout first; its password into the 0600 settings, never printed or on a command line', () => {
  const dir = folder();
  const settings = path.join(dir, 'plugin.freescout.settings.yml');
  fs.writeFileSync(settings, read('config/plugin.freescout.settings.yml'));
  const script = (answer: string) => [
    `WORKSPACE_CONFIG="${dir}" ; doc_name=dev ; PROJECT_NAME=helpdesk ; account_name=webmaster ; account_pass=x`,
    'freescout_url() { echo https://helpdesk.ddev.site ; }',
    `freescout_site() { cat > "${dir}/who-input.json" ; echo '${answer}' ; }`,
    'freescout_connect developer@example.com ; echo "connect: $?"',
  ].join('\n');
  const refused = bash(script('{"ok":false,"error":"no"}'), dir);
  assert.match(refused.out, /^connect: 1$/m);
  assert.match(refused.out, /does not know developer@example\.com as an active user with that password: nothing was changed/);
  assert.match(fs.readFileSync(settings, 'utf8'), /^password: CHANGE_ME$/m, 'a refused user changes nothing');
  const ok = bash(script('{"ok":true,"user":{}}'), dir);
  assert.match(ok.out, /^connect: 0$/m);
  assert.doesNotMatch(ok.out, /dD\.123123ddd/, 'the password is never printed');
  assert.strictEqual(JSON.parse(fs.readFileSync(path.join(dir, 'who-input.json'), 'utf8')).email, 'developer@example.com', 'FreeScout is asked about the user on the input');
  const text = fs.readFileSync(settings, 'utf8');
  assert.match(text, /^site: "dev\/helpdesk"$/m);
  assert.match(text, /^url: https:\/\/helpdesk\.ddev\.site$/m);
  assert.match(text, /^username: "developer@example\.com"$/m);
  assert.match(text, /^password: "dD\.123123ddd"$/m);
  assert.match(text, /^default_scope: "Webship Support"$/m);
  assert.strictEqual(fs.statSync(settings).mode & 0o777, 0o600);
  assert.match(fn('freescout_connect'), /read -r -s -p/, 'another user\'s password is typed, not shown');
});

test('--work: one of the tracker\'s verbs, its input a 0600 file removed once read; another file or verb is refused', () => {
  const dir = folder();
  const run = (verb: string, mode: number) => {
    const input = path.join(dir, `in-${verb}-${mode}.json`);
    fs.writeFileSync(input, '{"email":"developer@example.com","password":"p"}');
    fs.chmodSync(input, mode);
    const r = bash(`freescout_site() { echo "verb $1: $(cat)" ; }\nfreescout_work ${verb} "${input}" ; echo "work: $?"`, dir);
    return { out: r.out, left: fs.existsSync(input) };
  };
  const ok = run('conversations', 0o600);
  assert.match(ok.out, /^verb conversations: \{"email":"developer@example\.com","password":"p"\}$/m, 'the input reaches the site script on its input');
  assert.match(ok.out, /^work: 0$/m);
  assert.strictEqual(ok.left, false, 'the input is removed once read');
  const open = run('conversations', 0o644);
  assert.match(open.out, /must be readable by its owner only/);
  assert.strictEqual(open.left, false);
  assert.match(run('accounts', 0o600).out, /--work takes who, mailboxes-of, users-of, conversations, conversation, reply, note, status, assign or create, not accounts\./, 'the site\'s own verbs are not the tracker\'s');
});

test('the site script: FreeScout\'s own application and models, its input on stdin, every user checked by its hasher and policies', () => {
  assert.match(SITE, /^if \(PHP_SAPI !== 'cli'\) \{ exit\(1\); \}$/m);
  assert.match(SITE, /^\$raw = stream_get_contents\(STDIN\);$/m, 'what it reads comes on its input');
  assert.match(SITE, /\$app->make\(Illuminate\\Contracts\\Console\\Kernel::class\)->bootstrap\(\);/, 'FreeScout\'s own Laravel application');
  for (const verb of ['admin', 'mailboxes', 'accounts', 'cancel', 'sample', 'counts', 'list', 'tidy', 'who', 'mailboxes-of', 'users-of', 'conversations', 'conversation', 'reply', 'note', 'status', 'assign', 'create']) {
    assert.match(SITE, new RegExp(`'${verb}' => '`), `the site script answers ${verb}`);
  }
  assert.match(php('user_of'), /\\Hash::check\(\$password, \(string\) \$user->password\)/, 'FreeScout\'s hasher checks the password');
  assert.match(php('user_of'), /User::STATUS_ACTIVE/, 'a disabled user is refused');
  assert.match(php('conversation_for'), /\\Gate::forUser\(\$user\)->allows\('view', \$c\)/, 'FreeScout\'s own policy: a conversation the user may not view is refused');
  assert.match(php('conversation_for'), /\\Gate::forUser\(\$user\)->allows\(\$ability, \$c\)/, 'and one it may not change');
  assert.match(php('conversation_for'), /Conversation::where\(Conversation::numberFieldName\(\), /, 'a conversation by the number FreeScout shows (its id, unless its custom numbering is on)');
  assert.doesNotMatch(SITE, /where\('number'/, 'never the raw number column');
  assert.match(php('save_user'), /\\Hash::check\(\$a\['password'\]/, 'a password is set only when it differs');
  assert.match(php('save_user'), /\\Hash::make\(\$a\['password'\]\)/, 'FreeScout\'s hasher');
  assert.match(php('make_conversation'), /Conversation::create\(/, 'FreeScout\'s own way to make a conversation');
  assert.match(php('tidy'), /'like', SITE_TEST_PREFIX \. '%'/, 'only the conversations of a test run');
  assert.match(php('tidy'), /->deleteForever\(\)/, 'FreeScout\'s own removal');
  assert.match(php('sample'), /there\./, 'once');
});

test('the assistant is told how to build, test and connect a site, and that the tracker works only the sites this workspace builds', () => {
  const told = assistantContext();
  for (const c of COMMANDS) assert.ok(told.includes(c), `the assistant is told about ${c}`);
  for (const a of AGENTS) assert.ok(told.includes(a), `the assistant is told about ${a}`);
  assert.match(told, /768 MB of free memory/);
  assert.match(told, /--connect <email>/);
  assert.match(told, /ONLY the sites this workspace builds/);
  assert.match(told, /paid module/);
  assert.match(told, /a note, never mailed to the customer/);
  assert.match(told, /demo seeder is not run/);
});

test('the docs say container-based, name only what ships, say the tracker is local only, and carry no personal value', () => {
  const docs = ['README.md', ...manifest.ai.agents, 'scripts/functions/fun-freescout.sh', 'config/plugin.freescout.settings.yml'];
  for (const f of docs) {
    const src = read(f);
    assert.doesNotMatch(src, /DDEV-only/i, `${f}: the workspace is container-based, DDEV by default`);
    assert.doesNotMatch(src, /\/home\/(?!YOUR_USER)[a-z]/, `${f} carries no personal path`);
    const mails = src.match(/[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+\.[a-z]{2,}/g) || [];
    for (const m of mails) assert.match(m, /@example\.(com|org)$/, `${f}: ${m} is not an example address`);
  }
  const readme = read('README.md');
  for (const c of COMMANDS) assert.ok(readme.includes(c), `the README lists ${c}`);
  const keys = [...read('config/plugin.freescout.settings.yml').matchAll(/^([a-z_]+):/gm)].map((m) => m[1]);
  assert.ok(keys.length >= 14);
  for (const k of keys) assert.ok(readme.includes(`\`${k}\``), `the README describes the setting ${k}`);
  const flat = readme.replace(/\s+/g, ' ');
  assert.match(flat, /only the sites this workspace builds/i, 'the tracker works only the sites this workspace builds');
  assert.match(flat, /paid module/, 'and why');
  assert.match(flat, /1\.8\.253/);
  assert.match(flat, /aef194057f86/);
  assert.match(flat, /AGPL-3\.0/, 'FreeScout\'s licence, and that no code of it is carried');
  assert.match(read('config/settings.labels.yml'), /only the sites this workspace builds/, 'the settings label says so too');
});
