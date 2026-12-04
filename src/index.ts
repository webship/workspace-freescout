/**
 * FreeScout for Webship Workspace: a platform plugin and a provider of the tracker family.
 *
 * What the package carries is placed by the installer from the manifest: the builder and the tool in the sites
 * folders, their functions and argparse under core/scripts/plugins/freescout/ (with the PHP script the builder runs with
 * FreeScout's own application in the web container, and the first feature of a site), and its AI items (ai/ in this
 * package) in the folder of their kind.
 *
 * What register() adds: the conversations of a FreeScout site this workspace builds as work items
 * (@webship.co/workspace-tracker): the FREESCOUT menu on the project rows, the list of a mailbox, one conversation with
 * its thread, analyze, do the work with the workspace's AI CLI on a branch, and, with writes on, a note, a status, an
 * assignee and a new conversation, each a person's click after a preview. FreeScout's API is a paid module, which this
 * plugin does not use, so the tracker works through the site's tool as the person's own user: only the sites this
 * workspace builds. And what the assistant is told.
 *
 * Everything the dashboard is asked for goes through `api`; this package requires nothing from the dashboard's own
 * files, so it can be installed from npm and removed without a trace.
 */

import type { PluginApi } from '@webship.co/workspace-plugin-api';
import { registerTracker } from '@webship.co/workspace-tracker';

import { freescoutTracker } from './lib/tracker';

export { freescoutTracker };

/** The plugin's name: a site is a php project in containers that the plugin claims, and the core's tools call its functions under it. */
export const PLATFORM = 'freescout';

/** The commands the installer places in every sites folder. */
export const COMMANDS = ['cmd-freescout-project.sh', 'cmd-tools-freescout-cli.sh'];

/** The users the installer places in the AI Agents folder. */
export const AGENTS = ['freescout-site-builder', 'freescout-tester', 'freescout-conversation-worker'];

/** The skill the installer places in the AI Skills folder (a folder each, with its SKILL.md). */
export const SKILLS = ['freescout-scenarios'];

/** The slash command the installer places in the AI Commands folder. */
export const AI_COMMANDS = ['freescout-test'];

/** The prompts the installer places in the AI Prompts folder: each a whole launch command for a new session. */
export const PROMPTS = ['freescout-build-and-test', 'freescout-conversation-to-branch'];

/** What the assistant is told about FreeScout sites in this workspace (the issues are told by the tracker). */
export function assistantContext(): string {
  return [
    'FreeScout (a plugin, @webship.co/workspace-freescout), the open-source help desk and shared mailbox: a site is built with',
    '`bash cmd-freescout-project.sh <name> --install --add-users --sample-content` from a sites folder (dev, test, sandboxes, demos):',
    'FreeScout 1.8.253, the release the plugin pins (its commit aef194057f86 checked), fetched from github.com/freescout-help-desk/freescout, on the Workspace\'s php stack (Apache, PHP 8.3, MariaDB 11.4),',
    'on DDEV at https://<name>.ddev.site, or with `--runtime docker`, `podman` or `kubernetes` at the address the runtime gives it.',
    'It is set up with FreeScout\'s own install steps (key:generate, migrate, its administrator, freescout:clear-cache, storage:link); its demo seeder is not run. The builder asks for 768 MB of free memory before it starts.',
    '`--install` makes the workspace account the help desk\'s administrator (it logs in with its email address); without it the site is left at FreeScout\'s own web installer (/install).',
    '`--add-users` adds the mailboxes Webship Support and Webship Sales and the default users, logging in with their email addresses: owner (administrator, every mailbox), developer (Webship Support) and sales (Webship Sales only);',
    '`--sample-content` adds conversations in both mailboxes from two customers, with an assignee, replies, a note and FreeScout\'s statuses (active, pending, closed).',
    '`bash cmd-tools-freescout-cli.sh <name>` says what the site is, its counts and its conversations;',
    '`--sample-content` adds the sample conversations later, `--tidy` removes the conversations a stopped test run left ("Webship test …") and the customers it made, `--add-users` gives the default users back their values and `--cancel-users` keeps them from logging in, `--upgrade` brings the site to the pinned release,',
    'and `--connect <email>` points the dashboard\'s FreeScout at the site as that user (its password in the plugin\'s settings, never shown).',
    'The dashboard\'s FreeScout tracker works ONLY the sites this workspace builds: FreeScout\'s API is a paid module, which the plugin does not use, so it runs the site\'s tool as the person\'s own user; its comment is a note, never mailed to the customer.',
    'A user sees the mailboxes it has access to, and FreeScout answers a conversation of another mailbox with "Access denied" (403). FreeScout\'s core has no customer login.',
    '`bash cmd-tools-testing.sh <name>` sets up webship-js with the FreeScout step pack; `--run` runs the suite.',
    `For FreeScout sites hand over to the agent \`${AGENTS[0]}\`, for testing one to \`${AGENTS[1]}\`, for working a conversation to \`${AGENTS[2]}\`.`,
    `The plugin also places the skill ${SKILLS.map((a) => `\`${a}\``).join(', ')} (the step pack's phrases, by area) in ai-skills/,`,
    `the command ${AI_COMMANDS.map((a) => `\`/${a} <site>\``).join(', ')} in ai-commands/ and the prompts ${PROMPTS.map((a) => `\`${a}\``).join(' and ')} in ai-prompts/.`,
    'Never run FreeScout\'s tools on the host for a project; removing the project removes its database and its files too.',
  ].join(' ');
}

export function register(api: PluginApi): void {
  registerTracker(api, freescoutTracker(api));
  if (typeof api.addAssistantContext === 'function') api.addAssistantContext(assistantContext);
}
