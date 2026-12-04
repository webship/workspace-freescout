---
name: freescout-scenarios
description: Write webship-js scenarios for a FreeScout site (the open-source help desk and shared mailbox) of the Webship Workspace from phrases that exist — the FreeScout step pack's steps by area (logging in and out and a refused login, test content, a new conversation, one conversation with its replies, notes, status and assignee, a mailbox's folders and the search, and what a user without access to a mailbox may not see), the sample conversations they read, and the traps found on real sites. Use when writing or fixing a FreeScout scenario.
---

# freescout-scenarios

Scenarios for a site built with the FreeScout plugin (`bash cmd-freescout-project.sh <site> --install --add-users
--sample-content`) in a container-based workspace (DDEV by default), tested with webship-js and
`@webship-js/freescout-steps` once `bash cmd-tools-testing.sh <site>` set the project up. Every phrase below exists in
the pack or in webship-js; a scenario names no platform.

## Accounts

- `Given I am a logged in user with the "developer" user`: `owner` (an administrator, every mailbox), `developer` (a
  user of Webship Support), `sales` (a user of Webship Sales only). `Given I am not logged in` is a visitor.
- The site logs in with the email address (`developer@example.com`), and shows the user's first name ("Developer") in
  its header.
- The accounts are made by the build (`cmd-tools-freescout-cli.sh <site> --add-users`); a suite never creates or
  deletes one, and never writes a password: it logs in by the handle.

## Phrases by area

| Area | Steps |
| --- | --- |
| Session | `I am a logged in user with the "developer" user`, `I log in with the "developer" user`, `I log in as "…" with the password "…"`, `the login should be refused with "These credentials do not match our records."`, `I am not logged in`, `I log out`, `I should be logged in as "Developer Test"` (or the handle), `I should not be logged in` |
| Refusals | `I should be refused the conversation "…"` (@js-off), `I should be refused with "Access denied"` |
| Test content | `there is a conversation "Webship test …"` (`in the mailbox "Webship Support"`; it goes after the scenario), `there is no conversation "Webship test …"` |
| New conversation | `I start a conversation "Webship test …" with "webship.customer@example.com"` (`with the message "…"`; it goes after the scenario) |
| One conversation | `I open the conversation "…"`, `I reply "…" to the conversation`, `I add the note "…" to the conversation`, `I set the status of the conversation to "Closed"`, `I assign the conversation to "Owner Test"` (or `"Me"`, `"Anyone"`), `the status of the conversation should be "…"`, `the conversation should be assigned to "…"` (`should not be assigned`), `the conversation should show the reply "…" by "…"` (`the note`, `the message`) |
| Lists | `I open the folder "Unassigned"` (`of the mailbox "…"`), `I search for "…"`, `the conversation list should show "…"` (`should not show`), `the conversation list should be empty` |

## The sample content

`--sample-content` adds, in Webship Support: "The login page does not keep the user name" (Customer Test's, active,
assigned to the developer, with the developer's reply "Reproduced on the test site." and the owner's note "The session
cookie is set too late."), "Exported reports have no date" (active, unassigned), "Attachments larger than 2 MB fail"
(closed), "The upload error page has no way back" (pending, assigned to the owner); in Webship Sales "The release
checklist of the site" (Buyer Test's, assigned to the sales user). A suite reads them and never changes them.

## Traps found on real sites

- A reply stays in the thread: change only a conversation the scenario made (`there is a conversation "Webship test
  …"`), which goes after it; `bash cmd-tools-freescout-cli.sh <site> --tidy` removes what a stopped run left.
- A reply leaves the conversation pending (its form's own status), as FreeScout does.
- The thread writes the session's own entries as "you": the steps read that as the session's user.
- After a note, a reply or a status, FreeScout returns to the folder: the steps open the conversation again.
- A conversation of a mailbox the user has no access to answers "Access denied" with status 403: give the scenario
  @js-off.
- The Unassigned folder leaves out an assigned conversation; Closed lists the closed ones.

## Whole features

`examples/` holds three features that pass on a site built with `--install --add-users --sample-content`: the session
(`session.feature`), a conversation worked by a user (`conversation.feature`) and what each user may see
(`permissions.feature`).

## The book

For any automated functional testing in this work (a Gherkin feature, a step definition, choosing a
step, a test run and its failures), read the book *Automated Functional Testing Recipes* first.

- **Where.** Use the first that exists: `.claude/automated-functional-testing-recipes/` in the project,
  `~/.claude/automated-functional-testing-recipes/` (installed by webship/webship-js-ai-agent,
  webship/webship-js-skills or webship/ai-agents), or
  https://github.com/webship/webship-js-ai-agent/tree/2.0.x/automated-functional-testing-recipes
- **How.** Its `README.md` first, then the chapter that matches the task (one file per chapter,
  named by its subject), not the single complete file.
- **Which wins.** The installed webship-js package and the step pack are the source of truth for
  step phrasing. When they differ from the book, follow them and say so.
- **For a site.** Start with `ch10-authentication-authorization.md` (logins, refusals and what each role may do),
  `ch07-waiting-dynamic-content.md` (waiting on the app's own signals) and `ch26-testing-cms-applications.md`
  (content made and removed, roles, a workflow across roles).
