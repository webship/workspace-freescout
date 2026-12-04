#!/usr/bin/env bash

# workspace-name: FreeScout (help desk)

# Installed by the FreeScout plugin (plugins.sh --install freescout); __WORKSPACE__ is the workspace it was installed into.
#
# Build a FreeScout site in containers on the Workspace's php stack (Apache, PHP and MariaDB), from FreeScout's code at
# the release this plugin pins: on DDEV at https://<name>.ddev.site. With --install FreeScout's own install steps run,
# the workspace account the help desk's administrator; with --add-users the mailboxes and the default users; with
# --sample-content their conversations.

# Bootstrap.
# Find the workspace tooling from this script, so a fresh clone needs no setup.
WORKSPACE_SCRIPTS="${WORKSPACE_SCRIPTS:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../core/scripts" && pwd)}";
source ${WORKSPACE_SCRIPTS}/bootstrap.sh || exit 1 ;

# Load workspace settings.
eval $(parse_yaml ${WORKSPACE_CONFIG}/workspace.__WORKSPACE__.settings.yml);

# Distribution.
distribution_name="freescout";
distribution_title="FreeScout";

ARGPARSE_DESCRIPTION="Build a ${distribution_title} site in __WORKSPACE__"
# The args file comes with the plugin: core/scripts/plugins/freescout/ is where plugins.sh --install puts it.
source ${WORKSPACE_SCRIPTS}/plugins/freescout/args/arg-freescout.sh || exit 1 ;

shift $#;

freescout_build ;
