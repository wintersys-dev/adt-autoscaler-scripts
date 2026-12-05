#!/bin/sh
#: Name:        update_database_firewall.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (update_database_firewall.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       update_database_firewall.sh [options]
#:              update_database_firewall.sh [-h|--help]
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

else
	echo "Application root configuration file missing at /home/homedir.dat" >&2
	exit 1
fi

extract_config_value_script="${HOME}/utilities/config/ExtractConfigValue.sh"

if [ -z "${1}" ] || [ -z "${2}" ]
then
	"${ECHO}" "Error: database_id and allow_list are required." >&2
	"${ECHO}" "Usage: $0  <database_id> <allow_list>" >&2
	exit 1
fi

database_id="${1}"
allow_list="${2}"

set -- "${database_id}"

OLD_IFS="${IFS}"
IFS=' '
for ip in ${allow_list}
do
	[ -z "${ip}" ] && continue

	case "${ip}" in
		*/*) cidr="${ip}" ;;
		*)   cidr="${ip}/32" ;;
	esac

	set -- "$@" --allow_list "${cidr}"
done
IFS="${OLD_IFS}"

set +e
TOKEN="$("${extract_config_value_script}" 'TOKEN')"
VPC_IP_RANGE="$("${extract_config_value_script}" 'VPCIPRANGE')"
set -e

set -- "$@" --allow_list "${VPC_IP_RANGE}"

if  [ -z "${TOKEN}" ]
then
	"${ECHO}" "Error: Failed to fetch required context variables (TOKEN)."  >&2
	exit 1
fi

export LINODE_CLI_TOKEN="${TOKEN}"

set -- "$@" --allow_list "${VPC_IP_RANGE}"

set +e
/usr/local/bin/linode-cli --no-defaults databases postgresql-update "$@"
exit_code="$?"
set -e

unset LINODE_CLI_TOKEN

if [ "${exit_code}" -ne 0 ]
then
	"${ECHO}" "Error: linode-cli databases postgresql-update failed with exit code ${exit_code}." >&2
	exit "${exit_code}"
fi

"${ECHO}" "Success: Linode Database PostgreSQL Update for ${database_id} applied correctly."
exit 0
