#!/usr/bin/env bash

# Installed by the FreeScout plugin (plugins.sh --install freescout); __WORKSPACE__ is the workspace it was installed into.
#
# A FreeScout site of this folder: what it is, its counts and its conversations; --add-users and --cancel-users the
# default users; --sample-content the sample conversations; --tidy what a stopped test run left; --upgrade the pinned
# release; --connect the dashboard's FreeScout to this site; --work the dashboard tracker's calls.

# Bootstrap.
# Find the workspace tooling from this script, so a fresh clone needs no setup.
WORKSPACE_SCRIPTS="${WORKSPACE_SCRIPTS:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../core/scripts" && pwd)}";
source ${WORKSPACE_SCRIPTS}/bootstrap.sh || exit 1 ;

# Load workspace settings.
eval $(parse_yaml ${WORKSPACE_CONFIG}/workspace.__WORKSPACE__.settings.yml);

ARGPARSE_DESCRIPTION="A FreeScout site of __WORKSPACE__: what it is, its users, its sample conversations"
# The args file comes with the plugin: core/scripts/plugins/freescout/ is where plugins.sh --install puts it.
source ${WORKSPACE_SCRIPTS}/plugins/freescout/args/arg-freescout-cli.sh || exit 1 ;

shift $#;

freescout_cli_tool ;
