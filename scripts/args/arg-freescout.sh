#!/usr/bin/env bash

argparse "$@" <<ARGEOF || exit 1
parser.add_argument('PROJECT_NAME',
                    help='The name of the project: its folder, its project in containers and its host name.')
parser.add_argument('--runtime',
                    dest='RUNTIME',
                    default="_none_",
                    choices=['ddev', 'docker', 'podman', 'kubernetes'],
                    help='The container runtime to build on: ddev (the default), docker (Docker Compose), podman or kubernetes. FreeScout is not proven on Lando or Docksal yet.')
parser.add_argument('-i', '--install',
                    action='store_true',
                    default=False,
                    help='Set FreeScout up with its own install steps (key:generate, migrate, its administrator, freescout:clear-cache, storage:link), the workspace account the help desk\'s administrator. Without it the site is left at FreeScout\'s own web installer, /install.')
parser.add_argument('-a', '--add-users',
                    action='store_true',
                    default=False,
                    help='With --install, add the mailboxes Webship Support and Webship Sales and the default users the test scenarios log in as: owner (administrator), developer (Webship Support) and sales (Webship Sales).')
parser.add_argument('-s', '--sample-content',
                    action='store_true',
                    default=False,
                    help='With --install and --add-users, add the sample conversations the step pack and the tracker are tested on: in both mailboxes, with an assignee, replies, a note and FreeScout\'s statuses.')
parser.add_argument('-v', '--release',
                    dest='FREESCOUT_VERSION',
                    default="",
                    help='The release of FreeScout: only 1.8.253, the release this plugin pins (its commit checked), is built. Example: --release 1.8.253')
parser.add_argument('-l', '--launch',
                    action='store_true',
                    default=False,
                    help='Open the site in a browser when it is ready.')
ARGEOF
