#!/bin/sh
#: Name:        delete_record.sh
#: Purpose:     Deletes a specific DNS record from a Linode domain via linode-cli.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       delete_record.sh <domain_id> <record_id>
#:              delete_record.sh [-h|--help]
#:              Parameters:
#:              $1         [Required] Unique numerical identifier of the target Linode DNS domain
#:              $2         [Required] Unique numerical identifier of the target Linode DNS record
#:              Environment:
#:              HOME       Resolved automatically from /home/homedir.dat
#:              Dependencies:
#:              - /home/homedir.dat
#:              - ${HOME}/utilities/config/ExtractConfigValue.sh
#:              - /usr/local/bin/linode-cli
#:              - External binaries: cat, echo, grep, cut
#:              Exit Codes:
#:              0          Target DNS domain record deleted cleanly
#:              *          Missing /home/homedir.dat, missing arguments, missing TOKEN, or bubbled CLI exit code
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

if [ -r /home/homedir.dat ]
then
	HOME="$(cat /home/homedir.dat)"
	[ -r "${HOME}/utilities/config/Environment.sh" ] && . "${HOME}/utilities/config/Environment.sh"

	if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
	then
		"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
		exit 0
	fi

else
	echo "Application root configuration file missing at /home/homedir.dat" >&2
	exit 1
fi

extract_config_value_script="${HOME}/utilities/config/ExtractConfigValue.sh"

if [ -z "${1}" ] || [ -z "${2}" ]
then
	"${ECHO}" "Error: Domain ID and Record ID arguments are required." >&2
	"${ECHO}" "Usage: $0 <domain_id> <record_id>" >&2
	exit 1
fi

domain_id="${1}"
record_id="${2}"

set +e
TOKEN="$("${extract_config_value_script}" 'TOKEN')"
set -e

if [ -z "${TOKEN}" ]
then
	"${ECHO}" "Error: Failed to fetch required context variables (TOKEN)." >&2
	exit 1
fi

export LINODE_CLI_TOKEN="${TOKEN}"

set +e
/usr/local/bin/linode-cli --no-defaults --json domains records-delete "${domain_id}" "${record_id}"
exit_code="$?"
set -e

unset LINODE_CLI_TOKEN

if [ "${exit_code}" -ne 0 ]
then
	"${ECHO}" "Error: linode-cli domains records-delete failed with exit code ${exit_code}." >&2
	exit "${exit_code}"
fi

exit 0
