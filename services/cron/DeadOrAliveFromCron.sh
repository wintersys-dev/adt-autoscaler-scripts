#!/bin/sh
#: Name:        DeadOrAliveFromCron.sh
#: Purpose:     Cron-triggered health check orchestrator on the autoscaler that evaluates and terminates dead reverse proxies and webservers.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       DeadOrAlive.sh
#:              DeadOrAlive.sh [-h|--help]
#:              Parameters:
#:              None       Reads runtime configuration via ListFromDatastore.sh and ExtractConfigValue.sh.
#:              Environment:
#:              HOME       Root directory of the autoscaler deployment toolkit
#:              Dependencies:
#:              - ${HOME}/services/datastore/config/wrapper/ListFromDatastore.sh
#:              - ${HOME}/utilities/config/ExtractConfigValue.sh
#:              - ${HOME}/autoscaler/DeadOrAliveReverseProxies.sh
#:              - ${HOME}/autoscaler/DeadOrAliveWebservers.sh
#:              - External binaries: echo, grep, cut, mkdir, rm
#:              Exit Codes:
#:              0          Health check cycle completed cleanly, or skipped (not installed / already running)
#:              1          Missing HOME environment or non-executable autoscaler sub-scripts
###################################################################################
# License Agreement:
# This file is part of The Wintersys Agile Deployment Toolkit.
# The Agile Deployment Toolkit is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.
# The Agile Deployment Toolkit is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.
# You should have received a copy of the GNU General Public License
# along with The Agile Deployment Toolkit.  If not, see <http://gnu.org>.
############################################################################
set -e
if [ -r /home/homedir.dat ]
then
	HOME="$(cat /home/homedir.dat)"
	[ -r "${HOME}/utilities/config/Environment.sh" ] && . "${HOME}/utilities/config/Environment.sh"

	if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
	then
		"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
		exit 0
	fi

fi

list_from_datastore_script="${HOME}/services/datastore/config/wrapper/ListFromDatastore.sh"
extract_config_value_script="${HOME}/utilities/config/ExtractConfigValue.sh"
dead_or_alive_reverse_proxies_script="${HOME}/autoscaler/DeadOrAliveReverseProxies.sh"
dead_or_alive_webservers_script="${HOME}/autoscaler/DeadOrAliveWebservers.sh"

set -e

# Verify that HOME is set in the cron execution environment
if [ -z "${HOME}" ] || [ ! -d "${HOME}" ]
then
	"${ECHO}" "HOME environment variable is unset or invalid." >&2
	exit 1
fi

# Abort silently if the deployment has not completed initial installation
installed_flag="$("${list_from_datastore_script}" "config" "INSTALLED_SUCCESSFULLY")"
if [ -z "${installed_flag}" ]
then
	exit 0
fi

# Ensure runtime directory exists and acquire an atomic lockfile to prevent overlapping cron runs
runtime_dir="${HOME}/runtime"
lockfile="${runtime_dir}/deadoralivelock.file"

if [ ! -d "${runtime_dir}" ]
then
	"${MKDIR}" -p "${runtime_dir}"
fi

if ! (set -C; : > "${lockfile}") 2>/dev/null
then
	exit 0
fi

# Guarantee lockfile removal on normal exit or termination signals
cleanup()
{
	"${RM}" -f "${lockfile}"
}
trap cleanup EXIT INT TERM HUP QUIT

# Retrieve reverse proxy count from deployment configuration
NO_REVERSE_PROXIES="$("${extract_config_value_script}" 'NOREVERSEPROXIES')"

# Evaluate reverse proxy health if reverse proxies are enabled in this deployment
if [ -n "${NO_REVERSE_PROXIES}" ] && [ "${NO_REVERSE_PROXIES}" != "0" ]
then
	if [ ! -x "${dead_or_alive_reverse_proxies_script}" ]
	then
		"${ECHO}" "Error: Reverse proxy health check script missing or not executable at ${dead_or_alive_reverse_proxies_script}" >&2
		exit 1
	fi

	set +e
	"${dead_or_alive_reverse_proxies_script}"
	rp_exit_code="$?"
	set -e

	if [ "${rp_exit_code}" -ne 0 ]
	then
		"${ECHO}" "Error: DeadOrAliveReverseProxies.sh failed with exit code ${rp_exit_code}." >&2
	fi
fi

# Evaluate webserver health
if [ ! -x "${dead_or_alive_webservers_script}" ]
then
	"${ECHO}" "Error: Webserver health check script missing or not executable at ${dead_or_alive_webservers_script}" >&2
	exit 1
fi

set +e
"${dead_or_alive_webservers_script}"
ws_exit_code="$?"
set -e

if [ "${ws_exit_code}" -ne 0 ]
then
	"${ECHO}" "Error: DeadOrAliveWebservers.sh failed with exit code ${ws_exit_code}." >&2
	exit 1
fi

exit 0
