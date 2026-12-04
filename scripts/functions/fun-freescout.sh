#!/usr/bin/env bash

# FreeScout for the Webship Workspace: build a site of FreeScout (the open-source help desk and shared mailbox) on the
# Workspace's php stack from FreeScout's code at the release this plugin pins, set it up with FreeScout's own install
# steps (its .env, key:generate, migrate, its administrator, freescout:clear-cache, storage:link), make its mailboxes,
# its default users and its sample conversations, and wire its step pack into the testing setup.
#
# Placed by `plugins.sh --install freescout` in core/scripts/plugins/freescout/functions/, where bootstrap sources it
# after the core's own functions. Everything runs in containers, never on the host:
#   - DDEV (the default): a php project (Apache, PHP 8.3, MariaDB 11.4) with FreeScout in freescout/ (its public/ the
#     document root), at https://<name>.ddev.site; DDEV's mail catcher takes the site's mail.
#   - Docker Compose, Podman and Kubernetes (--runtime docker|podman|kubernetes), through the core's runtime layer: the
#     same php stack, at the address the runtime gives it (http://127.0.0.1:<port>, or the node's address on
#     Kubernetes); the stack's Mailpit takes the site's mail.
# Lando and Docksal are not proven yet: asked for one, the builder says so and changes nothing.
# FreeScout's code comes from github.com/freescout-help-desk/freescout: its release tag, fetched shallow with retries,
# checked to be the commit this plugin pins before anything runs; FreeScout ships its vendor/ in it, so there is no
# Composer step. Attachments live in FreeScout's storage/ in the project folder.
# The site's accounts and content go through FreeScout's own Laravel application and models in the web container
# (freescout-site.php): what it reads (accounts, passwords) comes on its input, never on a command line.
#
# The dashboard's tracker works the conversations of a site this Workspace builds only: FreeScout's API is a paid
# module, which this plugin does not use. It runs freescout-site.php through the tool (cmd-tools-freescout-cli.sh
# <site> --work …) as the person's own user, whose password FreeScout's hasher checks first.
#
# The container tool has no project type for FreeScout, so a site of this plugin is recognised by a file on DDEV
# (.ddev/config.freescout.yaml, written by the builder), and by the plugin's claim elsewhere.
# Four names are the ones the core's tools look for:
#   set_freescout_users          the default accounts                     (cmd-tools-add-users.sh <project> freescout)
#   add_freescout_users          make them, with their mailboxes          (the same tool, and --add-users of the builder)
#   cancel_freescout_users       keep them from logging in                (cmd-tools-cancel-users.sh <project> freescout)
#   testing_configure_freescout  the step pack in the testing stack       (cmd-tools-testing.sh <project>)

# The step pack a site is tested with, and the release line it is required at.
readonly FREESCOUT_STEPS_PACKAGE='@webship-js/freescout-steps';
readonly FREESCOUT_STEPS_VERSION='^2.0.0';

# The release this plugin pins: its tag and the commit the tag must be.
readonly FREESCOUT_RELEASE='1.8.253';
readonly FREESCOUT_COMMIT='aef194057f860e882e5699f043612e1bcedfa71e';
readonly FREESCOUT_REPOSITORY='https://github.com/freescout-help-desk/freescout.git';

# The folder of a site with the plugin's script and the site's own values, and the folder of FreeScout's code (its
# public/ the document root).
readonly FREESCOUT_FILES='workspace-freescout';
readonly FREESCOUT_CODE='freescout';

# The mailbox the default accounts work in, and the one kept to the owner and the sales user.
readonly FREESCOUT_MAILBOX='Webship Support';
readonly FREESCOUT_MAILBOX_EMAIL='support@example.com';
readonly FREESCOUT_PRIVATE_MAILBOX='Webship Sales';
readonly FREESCOUT_PRIVATE_MAILBOX_EMAIL='sales.desk@example.com';

# The free memory a build asks for, in MB: Apache and PHP, beside MariaDB.
readonly FREESCOUT_MEMORY_MB=768;

# The project's PHP and database: FreeScout 1.8 asks for PHP 7.4 to 8.x and MySQL or MariaDB.
readonly FREESCOUT_PHP='8.3';
readonly FREESCOUT_DATABASE='mariadb:11.4';

# The default accounts, the ones a scenario logs in as: FreeScout's users, by their email address. The owner is an
# administrator (every mailbox); the developer is a user of Webship Support; sales is a user of Webship Sales only.
# FreeScout logs in with the email address and shows a user's first name in its header. Accounts are configuration,
# made once on the site; a test suite never creates or deletes one. The workspace account, FreeScout's administrator
# made with --install, is not in this list.
function set_freescout_users() {
  users=(owner developer sales);
  local user ;
  for user in "${users[@]}" ; do
    printf -v "user_${user}_name" '%s' "${user}@example.com" ;
    printf -v "user_${user}_mail" '%s' "${user}@example.com" ;
    printf -v "user_${user}_password" '%s' 'dD.123123ddd' ;
    printf -v "user_${user}_fullname" '%s' "${user^} Test" ;
    printf -v "user_${user}_role" '%s' "${user}" ;
  done
}

# The runtime of the project in this folder, or of a new build (--runtime, else the workspace's setting, else DDEV).
function freescout_runtime() {
  if declare -f runtime_of > /dev/null ; then runtime_of "$@" ; else echo 'ddev' ; fi
}

# The address of the site in this folder (or of a new build named PROJECT_NAME, on DDEV); on another runtime the one
# the runtime gives it.
function freescout_url() {
  if [ "$(freescout_runtime)" != 'ddev' ] && declare -f rt_url > /dev/null ; then rt_url ; return ; fi
  echo "https://${1:-${PROJECT_NAME}}.ddev.site" ;
}

# Is this folder a FreeScout site of this plugin? On DDEV the builder leaves .ddev/config.freescout.yaml in it; on
# another runtime the project carries the plugin's claim.
function freescout_is_project() {
  local project_path="$1" ;
  [ -f "${project_path}/.ddev/config.freescout.yaml" ] && return 0 ;
  if declare -f rt_is_platform > /dev/null ; then rt_is_platform "${project_path}" freescout ; return $? ; fi
  return 1 ;
}

# Go to the project a tool was asked about, or say why not.
function freescout_enter_project() {
  local project_path="${WORKSPACE_ROOT}/${doc_name}/${PROJECT_NAME}";
  if [ ! -d "${project_path}" ] ; then
    echo "No project ${PROJECT_NAME} in ${WORKSPACE_ROOT}/${doc_name}." ;
    return 1 ;
  fi
  if ! freescout_is_project "${project_path}" ; then
    echo "${doc_name}/${PROJECT_NAME} is not a FreeScout site of this plugin." ;
    return 1 ;
  fi
  freescout_refresh_files "${project_path}" || return 1 ;
  cd "${project_path}" || return 1 ;
}

# The site's copy of the plugin's script (workspace-freescout/freescout-site.php), brought up to the installed
# plugin's, so a plugin updated with --install reaches the sites built before it.
function freescout_refresh_files() {
  local project_path="$1" from="${WORKSPACE_SCRIPTS}/plugins/freescout" ;
  [ -d "${project_path}/${FREESCOUT_FILES}" ] || return 0 ;
  if [ -f "${from}/freescout-site.php" ] && ! cmp -s "${from}/freescout-site.php" "${project_path}/${FREESCOUT_FILES}/freescout-site.php" ; then
    cp "${from}/freescout-site.php" "${project_path}/${FREESCOUT_FILES}/freescout-site.php" || return 1 ;
  fi
}

# A value of the site's own values (workspace-freescout/env), never printed by the tools.
function freescout_setting() {
  sed -n "s/^$1=\\(.*\\)\$/\\1/p" "${2:-.}/${FREESCOUT_FILES}/env" 2>/dev/null | head -n 1 ;
}

# The free memory of this machine, in MB (what the kernel says is available).
function freescout_free_memory() {
  awk '/^MemAvailable:/ { print int($2 / 1024) }' /proc/meminfo 2>/dev/null ;
}

# FreeScout's code at its release tag, fetched shallow (with retries; a fetch that stalls is given up and tried again)
# into the project's freescout/, and checked to be the commit this plugin pins: nothing else is run.
function freescout_fetch() {
  local project_path="$1" ;
  mkdir -p "${project_path}/${FREESCOUT_CODE}" || return 1 ;
  echo "Fetching FreeScout ${FREESCOUT_RELEASE} (${FREESCOUT_COMMIT:0:12}) from ${FREESCOUT_REPOSITORY}." ;
  (
    cd "${project_path}/${FREESCOUT_CODE}" || exit 1 ;
    if [ ! -d .git ] ; then git init -q && git remote add origin "${FREESCOUT_REPOSITORY}" || exit 1 ; fi
    local i ;
    for i in 1 2 3 4 5 ; do
      timeout 600 git -c http.lowSpeedLimit=1000 -c http.lowSpeedTime=60 fetch -q --depth 1 origin tag "${FREESCOUT_RELEASE}" < /dev/null && break ;
      [ "${i}" = 5 ] && { echo "FreeScout could not be fetched from ${FREESCOUT_REPOSITORY}." ; exit 1 ; } ;
      sleep 5 ;
    done
    git -c advice.detachedHead=false checkout -q "${FREESCOUT_RELEASE}" || exit 1 ;
    if [ "$(git rev-parse HEAD)" != "${FREESCOUT_COMMIT}" ] ; then
      echo "FreeScout's tag ${FREESCOUT_RELEASE} is not the commit this plugin pins (${FREESCOUT_COMMIT}): nothing is run from it." ;
      exit 1 ;
    fi
  ) ;
}

# Write the project's files: the plugin's script and, on DDEV, the claim (.ddev/config.freescout.yaml); on another
# runtime the plugin's claim.
function freescout_write_config() {
  local project_path="$1" runtime="${2:-ddev}" ;
  local from="${WORKSPACE_SCRIPTS}/plugins/freescout" ;
  if [ ! -f "${from}/freescout-site.php" ] ; then
    echo "freescout-site.php is not in ${from}: install the plugin (plugins.sh --install freescout)." ;
    return 1 ;
  fi
  mkdir -p "${project_path}/${FREESCOUT_FILES}" || return 1 ;
  cp "${from}/freescout-site.php" "${project_path}/${FREESCOUT_FILES}/" || return 1 ;
  if [ "${runtime}" != 'ddev' ] ; then
    ( cd "${project_path}" && rt_claim freescout ) || return 1 ;
    return 0 ;
  fi
  cat > "${project_path}/.ddev/config.freescout.yaml" <<YAMLEOF
# FreeScout in this project: its code at ${FREESCOUT_RELEASE} in ../${FREESCOUT_CODE} (its public/ the document root),
# the site's own values in ../${FREESCOUT_FILES}/env. Written by the FreeScout builder of the workspace; build again
# rather than editing.
web_environment:
  - FREESCOUT_RELEASE=${FREESCOUT_RELEASE}
YAMLEOF
}

# The site's own values (workspace-freescout/env, which only you can read): its release and its address.
function freescout_write_env() {
  local project_path="$1" base_url="$2" ;
  ( umask 077 && cat > "${project_path}/${FREESCOUT_FILES}/env" <<ENVEOF
# The values of this FreeScout site, made by the FreeScout builder of the workspace; never printed.
FREESCOUT_RELEASE=${FREESCOUT_RELEASE}
FREESCOUT_URL=${base_url}
ENVEOF
  ) ;
}

# FreeScout's own .env (freescout/.env, which only you can read): the site's address and the project's database;
# FreeScout's key:generate writes its key into it.
function freescout_write_dotenv() {
  local project_path="$1" base_url="$2" ;
  ( umask 077 && cat > "${project_path}/${FREESCOUT_CODE}/.env" <<ENVEOF
APP_URL=${base_url%/}
DB_CONNECTION=mysql
DB_HOST=db
DB_PORT=3306
DB_DATABASE=db
DB_USERNAME=db
DB_PASSWORD=db
APP_KEY=
ENVEOF
  ) ;
}

# Run a command line in the web container, in FreeScout's folder; what is piped in reaches it.
function freescout_exec() {
  ddev exec "cd /var/www/html/${FREESCOUT_CODE} && ${1}" ;
}

# The answer of FreeScout's login page, asked in the web container under the site's own host name: FreeScout refuses a
# host it does not trust ("Untrusted Host", 403), and it trusts the host of its APP_URL; and it sends a request to the
# scheme of its APP_URL (302), so the probe names that scheme as the router would. 200 once the site is up.
function freescout_probe() {
  local url host scheme ;
  url="$(freescout_url)" ;
  scheme="${url%%://*}" ;
  host="$(echo "${url}" | sed -e 's|^[a-z]*://||' -e 's|[:/].*$||')" ;
  ddev exec "curl -s -o /dev/null -m 15 -H 'Host: ${host}' -H 'X-Forwarded-Proto: ${scheme}' -w '%{http_code}' http://127.0.0.1/login" < /dev/null 2>/dev/null | tr -d '\r' | tail -1 ;
}

# Wait until the site answers, in the project's folder: up to five minutes. Before it is installed FreeScout sends the
# browser to its installer (302): that is FreeScout answering too.
function freescout_wait() {
  local attempt code="" ;
  for attempt in $(seq 1 100) ; do
    code="$(freescout_probe)" ;
    { [ "${code}" = '200' ] || [ "${code}" = '302' ] ; } && return 0 ;
    sleep 3 ;
  done
  echo "FreeScout did not answer (its login page: ${code:-none}); the end of the web server's log:" ;
  ddev logs --tail 40 < /dev/null 2>/dev/null ;
  return 1 ;
}

# Run a verb of freescout-site.php with FreeScout's own application in the web container. A payload (accounts,
# passwords) travels on the input, never on a command line.
function freescout_site() {
  freescout_exec "php /var/www/html/${FREESCOUT_FILES}/freescout-site.php $1 /var/www/html/${FREESCOUT_CODE}" ;
}

# The release the site runs, as FreeScout's own config says it (config/app.php, 'version').
function freescout_version() {
  sed -n "s/^[[:space:]]*'version'[[:space:]]*=>[[:space:]]*'\([^']*\)'.*/\1/p" \
    "${WORKSPACE_ROOT}/${doc_name}/${PROJECT_NAME}/${FREESCOUT_CODE}/config/app.php" 2>/dev/null | head -n 1 ;
}

# FreeScout's own install steps, in the web container, as its web installer runs them: its key (key:generate, whose
# output, the key, goes nowhere), its schema (migrate), its administrator (the workspace account, made by the site
# script with FreeScout's own User model and hasher, the password on its input), its caches (freescout:clear-cache),
# storage:link, and its mark of an installed site (storage/.installed). Its demo seeder (db:seed, which FreeScout's own
# installer leaves out) is not run.
function freescout_install() {
  freescout_exec "php artisan key:generate --force" < /dev/null > /dev/null 2>&1 || { echo "FreeScout's key:generate did not complete." ; return 1 ; } ;
  grep -q '^APP_KEY=base64:' "${FREESCOUT_CODE}/.env" || { echo "FreeScout's key:generate wrote no key into freescout/.env." ; return 1 ; } ;
  freescout_exec "php artisan migrate --force" < /dev/null > "${FREESCOUT_FILES}/migrate.log" 2>&1 || {
    echo "FreeScout's migrate did not complete; the end of what it said:" ; tail -n 15 "${FREESCOUT_FILES}/migrate.log" ; return 1 ;
  } ;
  FREESCOUT_ADMIN_MAIL="${account_mail:-${account_name}@example.com}" FREESCOUT_ADMIN_PASSWORD="${account_pass}" FREESCOUT_ADMIN_FIRST="${account_name^}" python3 -c '
import json, os
e = os.environ
print(json.dumps({"email": e["FREESCOUT_ADMIN_MAIL"], "password": e["FREESCOUT_ADMIN_PASSWORD"], "first": e["FREESCOUT_ADMIN_FIRST"], "last": "Workspace"}))' \
    | freescout_site admin > /dev/null || { echo "FreeScout's administrator could not be made." ; return 1 ; } ;
  freescout_exec "php artisan freescout:clear-cache" < /dev/null > /dev/null 2>&1 || { echo "FreeScout's freescout:clear-cache did not complete." ; return 1 ; } ;
  freescout_exec "php artisan storage:link" < /dev/null > /dev/null 2>&1 ;
  date -u +"FreeScout installed by the Webship Workspace's FreeScout builder, %FT%TZ" > "${FREESCOUT_CODE}/storage/.installed" || return 1 ;
}

# The mailboxes, as the mailboxes verb takes them.
function freescout_json_mailboxes() {
  python3 - "${FREESCOUT_MAILBOX}" "${FREESCOUT_MAILBOX_EMAIL}" "${FREESCOUT_PRIVATE_MAILBOX}" "${FREESCOUT_PRIVATE_MAILBOX_EMAIL}" <<'PYEOF'
import json, sys
print(json.dumps({"mailboxes": [{"name": sys.argv[1], "email": sys.argv[2]}, {"name": sys.argv[3], "email": sys.argv[4]}]}))
PYEOF
}

# The default accounts (set_freescout_users) as the JSON of the accounts verb: rows travel in FREESCOUT_ROWS.
function freescout_json_accounts() {
  local user user_mail user_password user_fullname user_role rows="" ;
  for user in "${users[@]}" ; do
    user_mail="user_${user}_mail"; user_password="user_${user}_password"; user_fullname="user_${user}_fullname"; user_role="user_${user}_role";
    rows="${rows}${!user_mail}"$'\x1f'"${!user_password}"$'\x1f'"${!user_fullname}"$'\x1f'"${!user_role}"$'\x1e' ;
  done
  FREESCOUT_ROWS="${rows}" python3 - "${FREESCOUT_MAILBOX}" "${FREESCOUT_PRIVATE_MAILBOX}" <<'PYEOF'
import json, os, sys
support, private = sys.argv[1:3]
mailboxes = {"owner": [support, private], "developer": [support], "sales": [private]}
accounts = []
for line in os.environ["FREESCOUT_ROWS"].split("\x1e"):
    if line:
        email, password, fullname, role = line.split("\x1f")
        first, _, last = fullname.partition(" ")
        accounts.append({"email": email, "password": password, "first": first, "last": last or "Test",
                         "role": "admin" if role == "owner" else "user", "mailboxes": mailboxes.get(role, [support])})
print(json.dumps({"accounts": accounts}))
PYEOF
}

# The sample conversations: from two customers, in both mailboxes, with an assignee, replies, a note, and FreeScout's
# statuses (active, pending, closed).
function freescout_json_sample() {
  python3 - "${FREESCOUT_MAILBOX}" "${FREESCOUT_PRIVATE_MAILBOX}" <<'PYEOF'
import json, sys
support, private = sys.argv[1:3]
cust = {"email": "customer@example.com", "first": "Customer", "last": "Test"}
conversations = [
    dict(cust, subject="The login page does not keep the user name", mailbox=support,
         message="After a wrong password the form is empty again.", assignee="developer@example.com",
         replies=[{"by": "developer@example.com", "text": "Reproduced on the test site."}],
         notes=[{"by": "owner@example.com", "text": "The session cookie is set too late."}], status="active"),
    dict(cust, subject="Exported reports have no date", mailbox=support, message="The CSV export has no date column."),
    dict(cust, subject="Attachments larger than 2 MB fail", mailbox=support, message="A 3 MB file gives an error page.",
         assignee="developer@example.com", replies=[{"by": "developer@example.com", "text": "Fixed with a larger upload limit."}],
         status="closed"),
    dict(cust, subject="The upload error page has no way back", mailbox=support,
         message="The error page has no link back to the form.", assignee="owner@example.com",
         replies=[{"by": "owner@example.com", "text": "Which browser do you use?"}], status="pending"),
    {"email": "buyer@example.com", "first": "Buyer", "last": "Test", "subject": "The release checklist of the site",
     "mailbox": private, "message": "The checklist for the next release.", "assignee": "sales@example.com"},
]
print(json.dumps({"conversations": conversations}))
PYEOF
}

# Build a FreeScout site from nothing: the project and FreeScout's code at its tag; with --install FreeScout's own
# install steps, the workspace account its administrator; with --add-users the mailboxes and the default users; with
# --sample-content their conversations. Without --install the site is left at FreeScout's own web installer
# (/install), for a person to fill in.
function freescout_build() {
  trim_project_name ;
  local release="${FREESCOUT_VERSION:-${site_freescout_release:-${FREESCOUT_RELEASE}}}" ;
  local project_path="${WORKSPACE_ROOT}/${doc_name}/${PROJECT_NAME}" ;
  local runtime ; runtime="$(cd "${WORKSPACE_ROOT}/${doc_name}" && freescout_runtime)" ;

  case "${runtime}" in
    ddev|docker|podman|kubernetes) ;;
    *) echo "FreeScout builds on DDEV, Docker Compose, Podman and Kubernetes for now (--runtime ddev, docker, podman or kubernetes), not on ${runtime}: that runtime is not proven for it yet. Nothing was changed." ; exit 1 ;;
  esac
  if [ "${runtime}" != 'ddev' ] && ! declare -f rt_claim > /dev/null ; then
    echo "--runtime ${runtime} needs a Webship Workspace whose runtimes know a platform's projects (rt_claim): update the workspace, or build on DDEV. Nothing was changed." ;
    exit 1 ;
  fi
  if [ "${release}" != "${FREESCOUT_RELEASE}" ] ; then
    echo "This plugin builds FreeScout ${FREESCOUT_RELEASE}, the release it pins (${FREESCOUT_COMMIT:0:12}), not ${release}. Nothing was changed." ;
    exit 1 ;
  fi
  if [ "${ADD_USERS}" == 'yes' ] && [ "${INSTALL}" != 'yes' ] ; then
    echo "--add-users needs --install: the default accounts go into the site --install sets up." ;
    exit 1 ;
  fi
  if [ "${SAMPLE_CONTENT}" == 'yes' ] && [ "${ADD_USERS}" != 'yes' ] ; then
    echo "--sample-content needs --add-users: the sample conversations are worked by the default users." ;
    exit 1 ;
  fi
  if [ ${#PROJECT_NAME} -gt 40 ] || ! [[ "${PROJECT_NAME}" =~ ^[a-z0-9][a-z0-9-]*$ ]] ; then
    echo "The project name ${PROJECT_NAME} must be small letters, digits and dashes (its address and its containers take it). Nothing was changed." ;
    exit 1 ;
  fi
  local free ; free="$(freescout_free_memory)" ;
  if [ -n "${free}" ] && [ "${free}" -lt "${FREESCOUT_MEMORY_MB}" ] ; then
    echo "FreeScout needs about ${FREESCOUT_MEMORY_MB} MB of free memory (Apache and PHP, and MariaDB); this machine has ${free} MB available now. Stop a site you do not need, then build again. Nothing was changed." ;
    exit 1 ;
  fi

  cd ${WORKSPACE_ROOT}/${doc_name} || exit 1 ;

  # A project of the same name goes first, with its containers and its volumes (FreeScout's database).
  drop_database ;
  rm -rf "${PROJECT_NAME:?}" ;
  mkdir -p "${PROJECT_NAME}" ;
  cd "${project_path}" || exit 1 ;

  freescout_fetch "${project_path}" || exit 1 ;
  if [ "${runtime}" = 'ddev' ] ; then
    ddev config --project-type=php --docroot=${FREESCOUT_CODE}/public --php-version=${FREESCOUT_PHP} --webserver-type=apache-fpm \
      --project-name=${PROJECT_NAME} --database=${FREESCOUT_DATABASE} --nodejs-version=$(ddev_nodejs_version) < /dev/null || exit 1 ;
  else
    # The runtime's own project: Docker Compose, Podman or Kubernetes, through the runtime layer: its php stack.
    ddev config --project-type=php --docroot=${FREESCOUT_CODE}/public --php-version=${FREESCOUT_PHP} --project-name=${PROJECT_NAME} \
      --database=${FREESCOUT_DATABASE} --auto < /dev/null || exit 1 ;
  fi
  freescout_write_config "${project_path}" "${runtime}" || exit 1 ;
  # The address once the runtime has given the project its port.
  local base_url ; base_url="$(freescout_url)" ;
  freescout_write_env "${project_path}" "${base_url}" || exit 1 ;
  freescout_write_dotenv "${project_path}" "${base_url}" || exit 1 ;

  echo "Starting the project: PHP ${FREESCOUT_PHP} and $(echo "${FREESCOUT_DATABASE}" | sed 's/^mariadb:/MariaDB /')." ;
  ddev_up start -y < /dev/null || exit 1 ;
  freescout_wait || exit 1 ;

  if [ "${INSTALL}" == 'yes' ] ; then
    echo "Setting FreeScout up with its own install steps: the workspace account (${account_mail:-${account_name}@example.com}) as its administrator." ;
    freescout_install || exit 1 ;
    freescout_wait || exit 1 ;
    if [ "${ADD_USERS}" == 'yes' ] ; then
      freescout_json_mailboxes | freescout_site mailboxes > /dev/null || { echo "FreeScout's mailboxes could not be made." ; exit 1 ; } ;
      set_freescout_users ;
      add_freescout_users || exit 1 ;
      cd "${project_path}" || exit 1 ;
      if [ "${SAMPLE_CONTENT}" == 'yes' ] ; then
        echo "Adding the sample content: conversations in ${FREESCOUT_MAILBOX} and ${FREESCOUT_PRIVATE_MAILBOX}, with an assignee, replies, a note and statuses." ;
        freescout_json_sample | freescout_site sample || exit 1 ;
      fi
      users=() ;
    fi
    echo "${doc_name} ${PROJECT_NAME} has been installed: FreeScout $(freescout_version) (${FREESCOUT_COMMIT:0:12}).";
    echo "The site: ${base_url}" ;
    echo "The workspace account logs in as ${account_mail:-${account_name}@example.com}, the help desk's administrator." ;
  else
    echo "${doc_name} ${PROJECT_NAME} is ready at ${base_url%/}/install: FreeScout's own web installer, for a person to fill in." ;
    echo "Build it again with --install (and --add-users) for the workspace account as its administrator and the default accounts.";
  fi

  if [ "${LAUNCH}" == 'yes' ] ; then
    ddev launch ;
  fi

  cd ${WORKSPACE_ROOT}/${doc_name};
}

# Make the default accounts, or give them back their names, passwords, roles and mailboxes. The list is loaded by the
# caller (set_freescout_users): the core's add_users, the builder, the tool.
function add_freescout_users() {
  freescout_enter_project || return 1 ;
  local user user_name user_mail user_password user_role ;
  for user in "${users[@]}" ; do
    user_name="user_${user}_name"; user_mail="user_${user}_mail"; user_password="user_${user}_password"; user_role="user_${user}_role";
    echo " ---------------------------------------------------------------- ";
    echo "      User name: ${!user_name}";
    echo "      User mail: ${!user_mail}";
    echo "  User password: ${!user_password}";
    echo "      User role: ${!user_role}";
    echo " ================================================================= ";
  done
  freescout_json_mailboxes | freescout_site mailboxes > /dev/null && freescout_json_accounts | freescout_site accounts > /dev/null ;
  local status=$? ;
  cd ${WORKSPACE_ROOT}/${doc_name};
  return ${status} ;
}

# Keep the default accounts from logging in (their work stays): users disabled; never the workspace account.
function cancel_freescout_users() {
  freescout_enter_project || return 1 ;
  local user user_name user_mail mails=() ;
  for user in "${users[@]}" ; do
    user_name="user_${user}_name"; user_mail="user_${user}_mail";
    echo " ---------------------------------------------------------------- ";
    echo "      User name: ${!user_name}";
    echo "      User mail: ${!user_mail}";
    echo " ================================================================= ";
    mails+=("${!user_mail}") ;
  done
  python3 -c 'import json, sys; print(json.dumps({"emails": sys.argv[1:]}))' "${mails[@]}" | freescout_site cancel ;
  local status=$? ;
  cd ${WORKSPACE_ROOT}/${doc_name};
  return ${status} ;
}

# Point the dashboard's FreeScout (core/config/plugin.freescout.settings.yml) at this site, as a user of it: the site
# (folder/project), the user's email address and its password go into the settings file, which only you can read,
# never on a screen or in a log; the mailbox Webship Support becomes the default one when none was set. The password is
# a default account's or the workspace account's when the login is one of them, else it is asked for (not shown as it
# is typed). FreeScout's hasher checks it on every call of the tracker.
function freescout_connect() {
  local login="$1" settings="${WORKSPACE_CONFIG}/plugin.freescout.settings.yml" password="" user user_mail user_password ;
  if ! [[ "${login}" =~ ^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+$ ]] ; then echo "--connect takes the email address of a user of the site." ; return 1 ; fi
  if [ ! -f "${settings}" ] ; then echo "No ${settings}: install the plugin first (plugins.sh --install freescout)." ; return 1 ; fi
  set_freescout_users ;
  for user in "${users[@]}" ; do
    user_mail="user_${user}_mail"; user_password="user_${user}_password";
    [ "${!user_mail}" = "${login}" ] && password="${!user_password}" ;
  done
  [ "${login}" = "${account_mail:-${account_name}@example.com}" ] && password="${account_pass}" ;
  if [ -z "${password}" ] ; then
    if [ ! -t 0 ] ; then echo "${login} is not a default account: run --connect ${login} in a terminal, to type its password." ; return 1 ; fi
    read -r -s -p "The password of ${login} (not shown): " password ; echo ;
  fi
  # FreeScout checks the user first: active, with this password.
  if ! FREESCOUT_CHECK_LOGIN="${login}" FREESCOUT_CHECK_PASSWORD="${password}" python3 -c '
import json, os
print(json.dumps({"email": os.environ["FREESCOUT_CHECK_LOGIN"], "password": os.environ["FREESCOUT_CHECK_PASSWORD"]}))' \
      | freescout_site who 2>/dev/null | tr -d '\r' | grep -q '^{"ok":true' ; then
    password='' ;
    echo "FreeScout does not know ${login} as an active user with that password: nothing was changed." ;
    return 1 ;
  fi
  FREESCOUT_NEW_PASSWORD="${password}" python3 - "${settings}" "${doc_name}/${PROJECT_NAME}" "$(freescout_url)" "${login}" "${FREESCOUT_MAILBOX}" <<'PYEOF' || { password='' ; return 1 ; }
import os, re, sys
path, site, url, login, scope = sys.argv[1:6]
password = os.environ['FREESCOUT_NEW_PASSWORD']
text = open(path).read()
def put(text, key, value):
    line = '%s: %s' % (key, value)
    if re.search(r'^%s:.*$' % key, text, re.M):
        return re.sub(r'^%s:.*$' % key, lambda m: line, text, count=1, flags=re.M)
    return text.rstrip('\n') + '\n' + line + '\n'
quote = lambda s: '"%s"' % s.replace('\\', '\\\\').replace('"', '\\"')
text = put(text, 'site', quote(site))
text = put(text, 'url', url)
text = put(text, 'username', quote(login))
text = put(text, 'password', quote(password))
if not re.search(r'^default_scope:[ \t]*[^ \t\n"]', text, re.M) and not re.search(r'^default_scope:[ \t]*"[^"]', text, re.M):
    text = put(text, 'default_scope', quote(scope))
fd = os.open(path + '.new', os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
with os.fdopen(fd, 'w') as f:
    f.write(text)
os.replace(path + '.new', path)
PYEOF
  password='' ;
  echo "The dashboard works the conversations of ${doc_name}/${PROJECT_NAME} as ${login} now: its password is in ${settings} (not shown here), and ${FREESCOUT_MAILBOX} is the default mailbox." ;
}

# The tracker's work on this site (--work <verb> --input <file>): the input, a JSON file only you can read (the user's
# email address and password, and what to do), goes to freescout-site.php on its input; the file is removed once read.
function freescout_work() {
  local verb="$1" input="$2" ;
  case "${verb}" in
    who|mailboxes-of|users-of|conversations|conversation|reply|note|status|assign|create) ;;
    *) echo "--work takes who, mailboxes-of, users-of, conversations, conversation, reply, note, status, assign or create, not ${verb}." ; return 1 ;;
  esac
  if [ -z "${input}" ] || [ ! -f "${input}" ] ; then echo "--work needs --input <file>." ; return 1 ; fi
  if [ -n "$(find "${input}" -perm /077 2>/dev/null)" ] ; then rm -f "${input}" ; echo "The input of --work must be readable by its owner only." ; return 1 ; fi
  local status=0 ;
  freescout_site "${verb}" < "${input}" || status=$? ;
  rm -f "${input}" ;
  return ${status} ;
}

# Bring the site to the release this plugin pins: FreeScout's code fetched again at its tag (its .env and storage/
# stay: they are not in the code), then FreeScout's own migrations and its clear-cache, as its own updater runs them.
function freescout_upgrade() {
  local project_path="${WORKSPACE_ROOT}/${doc_name}/${PROJECT_NAME}" ;
  echo "Bringing FreeScout to ${FREESCOUT_RELEASE} (${FREESCOUT_COMMIT:0:12})." ;
  freescout_fetch "${project_path}" || return 1 ;
  freescout_exec "php artisan migrate --force" < /dev/null 2>&1 | tr -d '\r' | tail -n 2 ;
  freescout_exec "php artisan freescout:clear-cache" < /dev/null > /dev/null 2>&1 ;
  freescout_wait > /dev/null && echo "FreeScout $(freescout_version) answers again." ;
}

# What cmd-tools-freescout-cli.sh does: the first of --add-users, --cancel-users, --sample-content, --tidy, --connect,
# --upgrade, --work that was asked for; with none of them, what the site is, its counts and its conversations.
function freescout_cli_tool() {
  trim_project_name ;
  if [ "${WORK}" != '_none_' ] ; then
    # The tracker's call: quiet, its answer the last line.
    freescout_enter_project > /dev/null || exit 1 ;
    freescout_work "${WORK}" "${WORK_INPUT}" ;
    exit $? ;
  fi
  freescout_enter_project || exit 1 ;

  [ "$(freescout_probe)" = '200' ] || ddev start -y < /dev/null > /dev/null || exit 1 ;
  freescout_wait > /dev/null || { echo "FreeScout of ${PROJECT_NAME} does not answer; start it again (ddev restart in ${doc_name}/${PROJECT_NAME})." ; exit 1 ; } ;

  set_freescout_users ;
  if [ "${ADD_USERS}" == 'yes' ] ; then
    add_freescout_users ;
  elif [ "${CANCEL_USERS}" == 'yes' ] ; then
    cancel_freescout_users ;
  elif [ "${SAMPLE_CONTENT}" == 'yes' ] ; then
    freescout_json_sample | freescout_site sample ;
  elif [ "${TIDY}" == 'yes' ] ; then
    # What a test run that was stopped half way left: its conversations ("Webship test …"), with their threads.
    echo '{}' | freescout_site tidy ;
  elif [ "${CONNECT}" != '_none_' ] ; then
    freescout_connect "${CONNECT}" ;
  elif [ "${UPGRADE}" == 'yes' ] ; then
    freescout_upgrade ;
  else
    echo "${doc_name}/${PROJECT_NAME}: FreeScout $(freescout_version)" ;
    echo "  the site:  $(freescout_url)" ;
    echo "  its counts: $(echo '{}' | freescout_site counts 2>/dev/null | tr -d '\r' | tail -n 1)" ;
    echo "" ;
    echo '{}' | freescout_site list ;
  fi
  cd ${WORKSPACE_ROOT}/${doc_name};
}

# The step pack in the testing stack of a FreeScout site. The core's testing_configure calls this in the project
# folder once webship-js is scaffolded and before the dependencies are installed; for a project that is not one of
# this plugin's it changes nothing.
#
# It adds the pack to package.json, lists its step definitions in cucumber.js after webship-js's own, gives cucumber.js
# the tags that keep the pack's assertions that must fail out of a normal run, the user that prepares and removes test
# content (manager: the owner), the mailbox the steps work in when they name none, and the users registry of the
# default accounts (a handle a scenario reads, mapped to an account; never the workspace account), and writes a first
# feature when the project has none of its own. Every part is skipped when it is already there, so a second run adds
# what the first missed and never resets a suite.
function testing_configure_freescout() {
  local project_path="$1";
  freescout_is_project "${project_path}" || return 0 ;
  if [ ! -f "${project_path}/cucumber.js" ] || [ ! -f "${project_path}/package.json" ] ; then
    echo "  FreeScout: cucumber.js is not here yet — run the testing setup again once webship-js is scaffolded." ;
    return 1 ;
  fi

  echo "Adding the FreeScout step pack (${FREESCOUT_STEPS_PACKAGE} ${FREESCOUT_STEPS_VERSION}).";
  set_freescout_users ;
  # FreeScout logs in with the email address, and shows a user's first name in its header.
  local registry="" user user_name user_password user_fullname ;
  for user in "${users[@]}" ; do
    user_name="user_${user}_name"; user_password="user_${user}_password"; user_fullname="user_${user}_fullname";
    registry="${registry}${user}|${!user_name}|${!user_password}|${!user_fullname}"$'\n' ;
  done

  local address ;
  address="$(cd "${project_path}" && freescout_url "$(sed -n 's/^name:[[:space:]]*"\{0,1\}\([A-Za-z0-9._-]*\)"\{0,1\}[[:space:]]*$/\1/p' .ddev/config.yaml 2>/dev/null | head -n 1)")" ;

  python3 - "${project_path}" "${FREESCOUT_STEPS_PACKAGE}" "${FREESCOUT_STEPS_VERSION}" 'FREESCOUT' "${registry}" "${address}" "${FREESCOUT_MAILBOX}" <<'PYEOF' || return 1
import json, re, sys

project, pack, version, prefix, registry, address, mailbox = sys.argv[1:8]

# package.json: the pack as a dev dependency, at the release line this plugin was proven on.
pkg_file = project + '/package.json'
pkg = json.load(open(pkg_file))
if pack not in pkg.get('dependencies', {}) and pack not in pkg.get('devDependencies', {}):
    pkg.setdefault('devDependencies', {})[pack] = version
    open(pkg_file, 'w').write(json.dumps(pkg, indent=4) + '\n')
    print('  package.json: %s %s' % (pack, version))

cucumber_file = project + '/cucumber.js'
src = open(cucumber_file).read()
before = src

if ('node_modules/%s/' % pack) not in src:
    line = "'node_modules/%s/tests/step-definitions/**/*.js'," % pack
    core = re.search(r"^([ \t]*)'node_modules/webship-js/tests/step-definitions/[^']*',.*$", src, re.M)
    opening = re.search(r"^([ \t]*)require:[ \t]*\[[ \t]*$", src, re.M)
    if core:
        src = src[:core.end()] + '\n' + core.group(1) + line + src[core.end():]
    elif opening:
        src = src[:opening.end()] + '\n' + opening.group(1) + '  ' + line + src[opening.end():]
    else:
        sys.exit("  cucumber.js has no require list this can add to. Add this line to it:\n    " + line)
    print('  cucumber.js: the step definitions of %s' % pack)

if not re.search(r"^[ \t]*tags:", src, re.M):
    default = re.search(r"^([ \t]*)default:[ \t]*\{[ \t]*$", src, re.M)
    if default:
        pad = default.group(1) + '  '
        block = [
            pad + "// The pack's assertions that must fail are no part of a normal run.",
            pad + "tags: process.env.CUCUMBER_TAGS || 'not @wip and not @must-fail',",
        ]
        src = src[:default.end()] + '\n' + '\n'.join(block) + src[default.end():]
        print('  cucumber.js: the tags that keep the assertions that must fail out of a normal run')

world = re.search(r"^([ \t]*)worldParameters:[ \t]*\{[ \t]*$", src, re.M)
if not world:
    sys.exit("  cucumber.js has no worldParameters block to add the users registry to.")
pad = world.group(1) + '  '
additions = []
if not re.search(r"^[ \t]*manager:", src, re.M):
    additions += [
        pad + "// The user that prepares and removes test content: the owner, who administers the help desk.",
        pad + "manager: process.env.MANAGER || 'owner',",
    ]
if not re.search(r"^[ \t]*mailbox:", src, re.M):
    additions += [
        pad + "// The mailbox the steps work in when they name none.",
        pad + "mailbox: process.env.MAILBOX || '%s'," % mailbox,
    ]
if not re.search(r"^[ \t]*users:[ \t]*\{", src, re.M):
    rows = [r.split('|') for r in registry.splitlines() if r.strip()]
    additions += [
        pad + "// The users registry: a handle a scenario reads, mapped to an account of the site (the default accounts:",
        pad + "// cmd-tools-freescout-cli.sh --add-users). Override one with %s_<HANDLE>_USER and %s_<HANDLE>_PASSWORD." % (prefix, prefix),
        pad + "users: {",
    ]
    for handle, login, password, display in rows:
        env = '%s_%s' % (prefix, handle.upper())
        additions.append(pad + "  %s: { username: process.env.%s_USER || '%s', password: process.env.%s_PASSWORD || '%s', name: '%s' }," % (handle, env, login, env, password, display))
    additions.append(pad + "},")
    print('  cucumber.js: the users registry (%s)' % ', '.join(r[0] for r in rows))
if additions:
    src = src[:world.end()] + '\n' + '\n'.join(additions) + src[world.end():]
    print('  cucumber.js: the managing user and the mailbox of the steps')

# The address the suite opens when LAUNCH_URL is not set: the placeholder of the scaffold becomes the site's.
placeholder = "process.env.LAUNCH_URL || 'http://localhost:8080'"
if placeholder in src:
    src = src.replace(placeholder, "process.env.LAUNCH_URL || '%s'" % address)
    print('  cucumber.js: the address of the site (%s)' % address)

if src != before:
    open(cucumber_file, 'w').write(src)
PYEOF

  # A first feature, when the project has none for the site yet.
  local feature="${WORKSPACE_SCRIPTS}/plugins/freescout/site.feature" ;
  if [ -f "${feature}" ] && [ ! -f "${project_path}/tests/features/site.feature" ] ; then
    mkdir -p "${project_path}/tests/features" && cp "${feature}" "${project_path}/tests/features/site.feature" \
      && echo "  tests/features/site.feature: a first feature for the conversations of the help desk" ;
  fi

  # The scenarios log in as the default accounts and read the sample conversations: make sure the site has them, once
  # it answers again (installing the testing stack may restart the project).
  if ! ( cd "${project_path}" && freescout_wait > /dev/null 2>&1 ) ; then
    echo "  FreeScout does not answer: is the site running (ddev start in ${project_path})? The default accounts and the sample content were not checked." ;
  elif ! ( cd "${project_path}" && add_freescout_users > /dev/null 2>&1 ) ; then
    echo "  The default accounts could not be written (bash cmd-tools-freescout-cli.sh <site> --add-users says why)." ;
  elif ! ( cd "${project_path}" && freescout_json_sample | freescout_site sample > /dev/null 2>&1 ) ; then
    echo "  The sample content could not be written (bash cmd-tools-freescout-cli.sh <site> --sample-content says why)." ;
  else
    echo "  the default accounts and the sample content are on the site (${users[*]})" ;
  fi
}
