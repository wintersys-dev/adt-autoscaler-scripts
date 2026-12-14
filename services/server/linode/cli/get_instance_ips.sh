#!/bin/sh
#: Name:        get_instance_ips.sh
#: Purpose:     Retrieves and unpacks IP addressing allocation metadata for a Linode server via linode-cli.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       get_instance_ips.sh <server_id>
#:              get_instance_ips.sh [-h|--help]
#:              Parameters:
#:              $1         [Required] Unique numeric identifier of the target Linode server instance
#:              Environment:
#:              HOME       Resolved automatically from /home/homedir.dat and exported
#:              Dependencies:
#:              - /home/homedir.dat
#:              - ${HOME}/utilities/config/ExtractConfigValue.sh
#:              - /usr/local/bin/linode-cli
#:              - External binaries: cat, echo, printf, grep, cut, jq
#:              Exit Codes:
#:              0          Target server IP allocation JSON object printed to stdout
#:              1          Missing /home/homedir.dat, invalid server ID, missing TOKEN/binaries, or CLI/jq error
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

if [ -z "${HOME}" ] || [ ! -d "${HOME}" ]
then
	"${ECHO}" "Error: Resolved HOME directory '${HOME}' is invalid." >&2
	exit 1
fi

if [ -z "${1}" ]
then
	"${ECHO}" "Error: Server ID argument is required." >&2
	"${ECHO}" "Usage: ${0} <server_id>" >&2
	exit 1
fi

server_id="${1}"

if ! "${PRINTF}" '%s\n' "${server_id}" | "${GREP}" -Eq '^[0-9]+$'
then
	"${ECHO}" "Error: Invalid numeric Linode server ID '${server_id}'." >&2
	exit 1
fi

extract_script="${extract_config_value_script}"
if [ ! -x "${extract_script}" ]
then
	"${ECHO}" "Error: ExtractConfigValue.sh missing or not executable at ${extract_script}" >&2
	exit 1
fi

set +e
TOKEN="$("${extract_script}" 'TOKEN')"
set -e

if [ -z "${TOKEN}" ]
then
	"${ECHO}" "Error: Failed to fetch required context variable (TOKEN)." >&2
	exit 1
fi

if [ ! -x /usr/local/bin/linode-cli ] || [ ! -x /usr/bin/jq ]
then
	"${ECHO}" "Error: Required binaries (/usr/local/bin/linode-cli or ${JQ}) missing or not executable." >&2
	exit 1
fi

trap 'unset LINODE_CLI_TOKEN' EXIT INT TERM
export LINODE_CLI_TOKEN="${TOKEN}"

set +e
raw_ips="$(/usr/local/bin/linode-cli --no-defaults --json linodes ips-list "${server_id}")"
exit_code="$?"
set -e

unset LINODE_CLI_TOKEN
trap - EXIT INT TERM

if [ "${exit_code}" -ne 0 ] || [ -z "${raw_ips}" ]
then
	"${ECHO}" "Error: linode-cli linodes ips-list failed with exit code ${exit_code}." >&2
	exit 1
fi

"${PRINTF}" '%s\n' "${raw_ips}" | "${JQ}" '.[]'
exit 0
