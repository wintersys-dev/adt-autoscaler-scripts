#!/bin/sh
#: Name:        ListServerIDs.sh
#: Purpose:     Routes server instance ID listing by server type/label to the active cloud provider driver.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       ListServerIDs.sh <server_type>
#:              ListServerIDs.sh [-h|--help]
#:              Parameters:
#:              $1         [Required] Server type prefix or unique machine label (e.g., ws-lon1-prod)
#:              Environment:
#:              HOME       Resolved automatically from /home/homedir.dat and exported
#:              Dependencies:
#:              - /home/homedir.dat
#:              - ${HOME}/utilities/config/ExtractConfigValue.sh
#:              - ${HOME}/services/server/<cloudhost>/ListServerIDs.sh
#:              - External binaries: cat, echo, printf, grep, cut
#:              Exit Codes:
#:              0          Server instance IDs resolved and printed cleanly (or empty when none exist)
#:              1          Missing /home/homedir.dat, missing argument, missing driver, or provider lookup failure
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
####################################################################################
set -e

# Resolve the server toolkit root directory from /home/homedir.dat
if [ -r /home/homedir.dat ]
then
	HOME="$(cat /home/homedir.dat)"
	[ -r "${HOME}/utilities/config/Environment.sh" ] && . "${HOME}/utilities/config/Environment.sh"

	if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
	then
		"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
		exit 0
	fi

	export HOME
else
	echo "Application root configuration file missing at /home/homedir.dat" >&2
	exit 1
fi

extract_config_value_script="${HOME}/utilities/config/ExtractConfigValue.sh"
list_server_i_ds_script="${HOME}/services/server/${CLOUDHOST}/ListServerIDs.sh"
list_server_i_ds_script_2="${CLOUDHOST}/ListServerIDs.sh"

if [ -z "${HOME}" ] || [ ! -d "${HOME}" ]
then
	"${ECHO}" "Error: Resolved HOME directory '${HOME}' is invalid." >&2
	exit 1
fi

if [ -z "${1}" ]
then
	"${ECHO}" "Error: Server type argument is required." >&2
	"${ECHO}" "Usage: ${0} <server_type>" >&2
	exit 1
fi

server_type="${1}"

extract_script="${extract_config_value_script}"
if [ ! -x "${extract_script}" ]
then
	"${ECHO}" "Error: ExtractConfigValue.sh missing or not executable at ${extract_script}" >&2
	exit 1
fi

set +e
CLOUDHOST="$("${extract_script}" 'CLOUDHOST')"
set -e

if [ -z "${CLOUDHOST}" ]
then
	"${ECHO}" "Error: Failed to retrieve CLOUDHOST configuration value." >&2
	exit 1
fi

script_path="${list_server_i_ds_script}"

if [ ! -f "${script_path}" ]
then
	"${ECHO}" "Error: Script not found at ${script_path}" >&2
	exit 1
fi

if [ ! -x "${script_path}" ]
then
	"${ECHO}" "Error: Script at ${script_path} is not executable." >&2
	exit 1
fi

set +e
result="$("${script_path}" "${server_type}" 2>/dev/null)"
exit_code="$?"
set -e

if [ "${exit_code}" -ne 0 ]
then
	"${ECHO}" "Error: "${list_server_i_ds_script_2}" failed with exit code ${exit_code}." >&2
	exit "${exit_code}"
fi

if [ -n "${result}" ]
then
	filtered_result="$(printf '%s\n' "${result}" | "${GREP}" -v 'Error' || true)"
	if [ -n "${filtered_result}" ]
	then
		"${ECHO}" "${filtered_result}"
	fi
fi

exit 0
