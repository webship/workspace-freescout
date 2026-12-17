# @webship.co/workspace-freescout

<!-- links:start -->
**Links:** [npm](https://www.npmjs.com/package/@webship.co/workspace-freescout) · [GitHub](https://github.com/webship/workspace-freescout) · [Issues](https://github.com/webship/workspace-freescout/issues) · [Releases](https://github.com/webship/workspace-freescout/releases) · [Docs](https://webship.co/docs/webship-workspace/1.0.x/plugins/freescout) · [Webship Workspace](https://webship.co/docs/webship-workspace/1.0.x)
<!-- links:end -->

FreeScout, the open-source help desk and shared mailbox, for the [Webship Workspace](https://github.com/webship/workspace),
a container-based workspace (DDEV by default). The plugin brings:

- **a builder**, `cmd-freescout-project.sh`: a real FreeScout site, 1.8.253 at the commit the plugin pins
  (`aef194057f86`), set up with FreeScout's own install steps, on the Workspace's php stack (Apache, PHP 8.3) and the
  project's own MariaDB, with the workspace account as the help desk's administrator, two mailboxes, the default users
  and sample conversations;
- **a tool**, `cmd-tools-freescout-cli.sh`: what a site is, its counts and its conversations, the default users, the
  sample conversations, a clean-up after a stopped test run, the pinned release again, and the dashboard's connection;
- **the step pack** [`@webship-js/freescout-steps`](https://github.com/webship/freescout-steps) wired into the
  workspace's testing setup, with a first feature for a site;
- **the conversations as work items** of the tracker family
  ([`@webship.co/workspace-tracker`](https://github.com/webship/workspace-tracker)), **for the sites this workspace
  builds only**: the FREESCOUT menu on a project row lists them, reads one with its thread, analyzes it, and lets the
  workspace's AI CLI work it on a branch, with a person in charge;
- **AI items** in their folders: three agents, a skill, a command and two prompts.

FreeScout's core only: the plugin uses none of its modules, paid or free.

## Install

From the workspace's root, the same four steps as Settings → Plugins:

```bash
bash core/scripts/plugins.sh --require @webship.co/workspace-freescout
bash core/scripts/plugins.sh --activate freescout --with-needs
bash core/scripts/plugins.sh --install freescout --with-needs
bash core/scripts/plugins.sh --configure freescout
```

Or the same steps with the core's command line, from the workspace: `webship-workspace plugin require freescout --with-needs`, then `plugin activate`, `plugin install` (and `plugin configure`) with the same name.

## What it needs

- A sites folder: one of the `dev`, `test`, `sandboxes` or `demos` plugins. The commands are placed there.
- The AI folders `ai-agents`, `ai-skills`, `ai-commands` and `ai-prompts`, where its AI items land.
- A container runtime: DDEV (the default), Docker Compose, Podman or Kubernetes (`--runtime`). Lando and Docksal are
  not proven for it yet: asked for one, the builder says so and changes nothing.
- A fetch of FreeScout's code from github.com with each build (about 50 MB: FreeScout ships its `vendor/`), and memory:
  the builder asks for 768 MB free before it starts (`free -m`).

## Build a site

```bash
cd ~/workspace/dev                             # or test, sandboxes, demos
bash cmd-freescout-project.sh helpdesk --install --add-users --sample-content
```

- **The code.** FreeScout's code comes from github.com/freescout-help-desk/freescout: the release tag 1.8.253, fetched
  shallow (with retries; a fetch that stalls is given up and tried again) and checked to be the commit the plugin pins
  (`aef194057f860e882e5699f043612e1bcedfa71e`) before anything runs. Another release is refused. FreeScout ships its
  `vendor/`: there is no Composer step.
- **The project.** On DDEV it is a php project (Apache and PHP 8.3) on the project's own MariaDB 11.4, with FreeScout
  in `freescout/` (its `public/` the document root), at `https://helpdesk.ddev.site`. FreeScout's own `.env` holds the
  site's address and the project's database, and only you can read it.
- **`--install`** runs FreeScout's own install steps in the web container, as its web installer runs them:
  1. `php artisan key:generate` (the key goes into `.env`; what the command prints, the key, goes nowhere);
  2. `php artisan migrate`;
  3. its administrator, the workspace account, made with FreeScout's own User model and hasher, the password on the
     input of the site script;
  4. `php artisan freescout:clear-cache`, then `php artisan storage:link`;
  5. its mark of an installed site.

  FreeScout's demo seeder (`db:seed`, which its own installer leaves out) is not run.
- **Without `--install`** the site is left at FreeScout's own web installer, `/install`, for a person to fill in.
- **`--add-users`** makes the mailboxes and the default users (below), and **`--sample-content`** the sample
  conversations.

A project of the same name is deleted first, with its database and its files. FreeScout keeps attachments in its
`storage/`, in the project folder. The site's own values are in `workspace-freescout/env` of the project, and only
their owner can read them; neither they nor FreeScout's `.env` are ever printed.

The users, mailboxes and conversations are made by the plugin's site script
(`workspace-freescout/freescout-site.php`), which boots FreeScout's own Laravel application in the web container and
uses its own models (User, Mailbox, Customer, Conversation, Thread): the passwords come on the script's input, never
on a command line.

### On Docker Compose, Podman and Kubernetes

```bash
bash cmd-freescout-project.sh helpdesk --install --add-users --sample-content --runtime docker   # or podman, kubernetes
```

The builder works through the Workspace's runtime layer there, and the site is the same: FreeScout 1.8.253 on the php
stack (Apache and PHP 8.3) and the project's own MariaDB 11.4, the same users and conversations, at the address the
runtime gives it (`http://127.0.0.1:<port>`, or the node's address and a NodePort on Kubernetes). The stack's Mailpit
catches its mail.

### The default accounts

| Account (its email) | Name | Role | Mailboxes |
| --- | --- | --- | --- |
| `owner@example.com` | Owner Test | administrator | Webship Support and Webship Sales |
| `developer@example.com` | Developer Test | user | Webship Support |
| `sales@example.com` | Sales Test | user | Webship Sales |

Each logs in with its email address and the password of the workspace's other default lists. FreeScout's core has no
customer login (its customer portal is a paid module): customers write in by email only.

### The sample content

Five conversations. In Webship Support, from Customer Test:
- "The login page does not keep the user name": active, assigned to the developer, with the developer's reply and the
  owner's note;
- "Exported reports have no date": active, unassigned;
- "Attachments larger than 2 MB fail": closed;
- "The upload error page has no way back": pending, assigned to the owner.

In Webship Sales, from Buyer Test: "The release checklist of the site", assigned to the sales user.

## The tool

```bash
bash cmd-tools-freescout-cli.sh helpdesk                                   # what the site is: release, address, counts, conversations
bash cmd-tools-freescout-cli.sh helpdesk --add-users                       # the mailboxes and default users back to their values
bash cmd-tools-freescout-cli.sh helpdesk --cancel-users                    # keep them from logging in (disabled)
bash cmd-tools-freescout-cli.sh helpdesk --sample-content                  # the sample conversations, when they are not there
bash cmd-tools-freescout-cli.sh helpdesk --tidy                            # remove what a stopped test run left
bash cmd-tools-freescout-cli.sh helpdesk --upgrade                         # the pinned release again, its migrations after
bash cmd-tools-freescout-cli.sh helpdesk --connect developer@example.com   # the dashboard works this site's conversations as developer
```

`--tidy` deletes for good the conversations titled "Webship test …" with FreeScout's own removal, and, once they have
no conversation left, the customers a test run made (`webship.…@example.com`) and a user's own address that a
conversation started by the tracker made a customer. `--work` and `--input` are the dashboard tracker's own: see below.

## The conversations as work items

**Only the sites this workspace builds.** FreeScout's API is a paid module, which this plugin does not use. So the
plugin's tracker works the conversations of a FreeScout site this workspace built, through that site's tool
(`cmd-tools-freescout-cli.sh <site> --work <verb> --input <file>`). The tool runs the site script with FreeScout's own
application and models in the site's web container, as the person's own user.

- **The input** (the user's email address and password, and what to do) is a JSON file only you can read, removed once
  read: no password is ever on a command line.
- **FreeScout checks:** its hasher checks the user's password on every call, and its own policies refuse what the user
  may not see or change.
- A site of someone else has no such tool, and the tracker cannot work it.

`bash cmd-tools-freescout-cli.sh <site> --connect <email>` connects the dashboard. FreeScout checks the user first. Then
the site (`<folder>/<project>`), the user's email address and its password go into the plugin's settings, which only
you can read. A default account's or the workspace account's password is known to the tool; another user's is typed,
not shown. Then the project rows of sites and code folders carry the **FREESCOUT** menu once they have a mailbox to work
against (`default_scope` as the mailbox's name, `Webship Support`, or one remembered from the list):

- **The list**: the open conversations of the mailbox (active and pending), mine (assigned to the user), assigned to
  someone, and a search of the subject or the number. A conversation's state is its status (active is open, pending is
  work going on, closed and spam are done).
- **One conversation** (`#6` or `6`: a number the whole site shares): the customer's message, its author with their
  standing, and the thread: the users' replies, the notes (marked as such) and the customer's further messages.
- **Analyze**: the AI CLI reads it and proposes a plan, with reading tools only.
- **Do the work**: the AI CLI works it on a new branch of the project (or a worktree), made from the default branch of
  the project's remote, in a screen session you watch. The conversation is saved as data, never as instructions.
- **Result**: the branch, its commits and the notes, the reviewer role, and the comment to post.
- With writes on (`allow_writes: true`), each your click after a preview:
  - a comment, which is a **note**: the users see it, the customer is not mailed;
  - a status (active, pending, closed, spam);
  - an assignee (`me`, or a user of the mailbox, by email address or name);
  - a new conversation in the mailbox, from the user's own address.

  A reply to the customer is a person's, in FreeScout.

**Who is inside.** An administrator of the help desk is an owner, another user a member, a customer (who may be anyone
who writes in) outside. A customer's conversation is analyze only unless you confirm it by its author's name
(`outsider_items: refuse` refuses it), and each thread entry's author counts on their own.

**The last editor** is the user of the conversation's newest reply or note.

**Credentials.** The user's password travels in a file only you can read, never on a command line. Before anything is
posted, the text is checked for credentials: the ones the tracker family knows, and the password of the settings.

FreeScout opens no pull request: push the branch and open its pull request from the project's forge menu (GITHUB,
GITLAB) when its remote is on a forge.

### Settings

`core/config/plugin.freescout.settings.yml` (Settings → Plugins → FreeScout):

| Key | What it is |
| --- | --- |
| `site` | The site of this workspace the tracker works, as `<folder>/<project>` (`dev/helpdesk`): only the sites this workspace builds |
| `url` | The site's address, for the links to its conversations, without a trailing slash |
| `username` | The email address of the user the dashboard reads (and, with writes on, writes) as |
| `password` | The password of that user: FreeScout checks it on every call. Never printed |
| `allow_writes` | Notes, statuses, assignees and new conversations to FreeScout; `false` by default |
| `max_agents` | Author sessions at once |
| `default_scope` | The mailbox a workspace project works against when it remembers none: its name, `Webship Support` |
| `scopes` | The mailboxes (their names) the list may be switched to; empty is any mailbox the user works in |
| `work_in` | `branch` (a new branch in the project) or `worktree` (outside the workspace folders) |
| `sandbox` | `required` (the AI CLI's sandbox, and no session without it) or `off` (a person's choice) |
| `network_domains` | The domains the sandbox allows (the project's package registries) |
| `allow_web` | Web fetch and web search in the author session |
| `comments_from` | The thread entries a saved conversation keeps: `members` (the users' replies and notes), `all` (the customers' messages too), `none` |
| `outsider_items` | A customer's conversation: `analyze` (work it only after a confirmation by name) or `refuse` |

## Testing a site

```bash
bash cmd-tools-testing.sh helpdesk                       # webship-js, the step pack, the users registry, a first feature
bash cmd-tools-testing.sh helpdesk --run
```

The testing setup adds the following to the project:
- `@webship-js/freescout-steps`, with its step definitions in `cucumber.js`;
- the managing user (`owner`), which makes and removes the test content in a browser session of its own, through the
  site's own pages;
- the mailbox of the steps (`Webship Support`);
- the users registry: `owner`, `developer` and `sales`, each logging in with its email address;
- `tests/features/site.feature`.

The suite leaves the site as it found it.

## AI items

| Kind | Item | What it is for |
| --- | --- | --- |
| Agent | `freescout-site-builder` | Build, look after and remove FreeScout sites |
| Agent | `freescout-tester` | Test a site with the step pack: look at the screens first, write scenarios, run, read |
| Agent | `freescout-conversation-worker` | Work a conversation on a branch, the writes left to a person |
| Skill | `freescout-scenarios` | The pack's phrases by area, the traps found on real sites, whole features |
| Command | `/freescout-test <site>` | Set the testing stack up, run the suite, report |
| Prompt | `freescout-build-and-test` | Build a site and prove it with its first feature |
| Prompt | `freescout-conversation-to-branch` | Work a conversation on a branch |

## Sponsor

Webship-js, its step packs, Webship Workspace and its plugins are free and open source. If they help your team, please [sponsor Webship](https://webship.co/sponsor). Sponsorship keeps them working with every new release of the platforms they test.

## Users and roles

The accounts the plugin makes on a site, the ones a scenario signs in as, each with a real role of FreeScout (the build makes them with its own tools).

| User | Role in FreeScout | What they can do |
| --- | --- | --- |
| `owner` | Administrator | Every mailbox, settings |
| `developer` | User (mailbox Support) | Works Support conversations |
| `sales` | User (mailbox Sales) | Works Sales conversations |

Roles as FreeScout documents them: https://github.com/freescout-help-desk/freescout/wiki/FAQ

## License

ISC (see `LICENSE`). FreeScout itself is AGPL-3.0: the plugin fetches FreeScout's own code at its release and carries
none of it; FreeScout's tests were read for their flows only.

## Languages

The strings this plugin draws are in `i18n/en.json`, written from the sources by the core's extractor, and translated in `i18n/ar.json`, which the manifest's `translations` ships. On a dashboard drawn in Arabic the plugin's menus, pages and settings labels are in Arabic; an older dashboard shows the English text.

After changing a text a person reads, run `WORKSPACE_APP=<core>/core/workspace-app npm run i18n` and add its translation to each catalog: `npm test` fails on a string that is not in the catalogs.

The words for its items can be the owner's: `labels` (`item`, `items`) in its settings, each one string or one per language (`item: { en: request, ar: … }`); empty keeps the provider's words.
