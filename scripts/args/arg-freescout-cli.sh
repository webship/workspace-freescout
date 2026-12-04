#!/usr/bin/env bash

argparse "$@" <<ARGEOF || exit 1
parser.add_argument('PROJECT_NAME',
                    help='The name of the FreeScout project in this folder.')
parser.add_argument('-a', '--add-users',
                    action='store_true',
                    default=False,
                    help='Make the mailboxes and the default users (owner, developer, sales), or give them back their names, passwords, roles and mailboxes.')
parser.add_argument('-c', '--cancel-users',
                    action='store_true',
                    default=False,
                    help='Keep the default users from logging in (disabled): their work stays.')
parser.add_argument('-s', '--sample-content',
                    action='store_true',
                    default=False,
                    help='Add the sample conversations the step pack and the tracker are tested on; a conversation of the same subject already there is left alone.')
parser.add_argument('-t', '--tidy',
                    action='store_true',
                    default=False,
                    help='Remove for good what a test run that was stopped half way left: its conversations, titled "Webship test …", with their threads, by FreeScout\'s own removal, and the customers it made.')
parser.add_argument('-u', '--upgrade',
                    action='store_true',
                    default=False,
                    help='Bring the site to the release this plugin pins: FreeScout\'s code at its tag, then its own migrations and clear-cache.')
parser.add_argument('--connect',
                    dest='CONNECT',
                    default="_none_",
                    help='Point the dashboard\'s FreeScout at this site as this user (its email address): the address and its password go into core/config/plugin.freescout.settings.yml (never shown). The tracker works only the sites this workspace builds.')
parser.add_argument('--work',
                    dest='WORK',
                    default="_none_",
                    help='For the dashboard\'s tracker: run one of its calls (who, mailboxes-of, users-of, conversations, conversation, reply, note, status, assign, create) as the user of --input.')
parser.add_argument('--input',
                    dest='WORK_INPUT',
                    default="",
                    help='With --work: a JSON file only you can read, with the user\'s email address and password and what to do; it is removed once read.')
ARGEOF
