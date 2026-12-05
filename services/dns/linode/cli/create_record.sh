#!/bin/sh
#: Name:        create_record.sh
#: Purpose:     Creates a new DNS zone or DNS record under a Linode domain via linode-cli.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       create_record.sh <domain_id|zone> <json_payload>
#:              create_record.sh [-h|--help]
#:              Parameters:
#:              $1         [Required] Target Linode domain ID, or literal "zone" to create a new master zone
#:              $2         [Required] Valid JSON payload defining DNS zone or record attributes
#:              Environment:
#:              HOME       Resolved automatically from /home/homedir.dat
#:              Dependencies:
#:              - /home/homedir.dat
#:              - ${HOME}/utilities/config/ExtractConfigValue.sh
#:              - /usr/local/bin/linode-cli
#:              - External binaries: cat, echo, grep, cut, jq
#:              Exit Codes:
#:              0          Target DNS domain zone or record created cleanly
#:              1          Missing /home/homedir.dat, missing arguments, missing TOKEN, or CLI failure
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
	"${ECHO}" "Error: Domain ID (or 'zone') and JSON payload arguments are required." >&2
	"${ECHO}" "Usage: $0 <domain_id|zone> <json_payload>" >&2
	exit 1
fi

domain_id="${1}"
json_payload="${2}"

set --

# Convert {"type":"A","name":"www","target":"1.2.3.4"} into --type A --name www --target 1.2.3.4
while IFS= read -r line
do
	[ -n "${line}" ] && set -- "$@" "${line}"
done <<EOF
$("${ECHO}" "${json_payload}" | "${JQ}" -r 'to_entries[] | select(.value != null and .value != "") | "--\(.key)", (.value | tostring)')
EOF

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
if [ "${domain_id}" = "zone" ]
then
	/usr/local/bin/linode-cli --no-defaults --json domains create "$@"
else
	/usr/local/bin/linode-cli --no-defaults --json domains records-create "${domain_id}" "$@"
fi
exit_code="$?"
set -e

unset LINODE_CLI_TOKEN

if [ "${exit_code}" -ne 0 ]
then
	"${ECHO}" "Error: linode-cli domains operation failed with exit code ${exit_code}." >&2
	exit "${exit_code}"
fi

exit 0
