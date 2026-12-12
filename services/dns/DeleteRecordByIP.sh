#!/bin/sh
#: Name:        DeleteRecordByIP.sh
#: Purpose:     Routes IP-based DNS record deletion requests to the active DNS provider backend script.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       DeleteRecordByIP.sh <website_url> <target_ip>
#:              DeleteRecordByIP.sh [-h|--help]
#:              Parameters:
#:              $1         [Required] Target website Fully Qualified Domain Name (FQDN)
#:              $2         [Required] Target IPv4 or IPv6 address of the DNS record to delete
#:              Environment:
#:              HOME       Resolved automatically from /home/homedir.dat
#:              Dependencies:
#:              - /home/homedir.dat
#:              - ${HOME}/utilities/config/ExtractConfigValue.sh
#:              - ${HOME}/services/dns/<DNSCHOICE>/DeleteRecordByIP.sh
#:              - External binaries: cat, echo, grep, cut
#:              Exit Codes:
#:              0          IP-based DNS record deletion routed and executed cleanly
#:              1          Missing /home/homedir.dat, missing arguments, missing DNSCHOICE, or backend failure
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
	"${ECHO}" "Application framework configuration file missing at /home/homedir.dat" >&2
	exit 1
fi

extract_config_value_script="${HOME}/utilities/config/ExtractConfigValue.sh"

if [ -z "${1}" ] || [ -z "${2}" ]
then
	"${ECHO}" "Error: 2 arguments are required." >&2
	"${ECHO}" "Usage: $0 <website_url> <target_ip>" >&2
	exit 1
fi

website_url="${1}"
target_ip="${2}"

set +e
DNS_CHOICE="$("${extract_config_value_script}" 'DNSCHOICE')"
set -e

if [ -z "${DNS_CHOICE}" ]
then
	"${ECHO}" "Error: DNS_CHOICE not set" >&2
	exit 1
fi

delete_record_by_ip_script="${HOME}/services/dns/${DNS_CHOICE}/DeleteRecordByIP.sh"

if [ ! -f "${delete_record_by_ip_script}" ]
then
	"${ECHO}"  "Error: Script not found at ${delete_record_by_ip_script}" >&2
	exit 1
fi

if [ ! -x "${delete_record_by_ip_script}" ]
then
	"${ECHO}"  "Error: Script at ${delete_record_by_ip_script} is not executable." >&2
	exit 1
fi

set +e
"${delete_record_by_ip_script}" "${website_url}" "${target_ip}"
exit_code="$?"
set -e

if [ "${exit_code}" -ne 0 ]
then
	"${ECHO}"  "Error: DeleteRecordByIP.sh failed with exit code ${exit_code}" >&2
	exit "${exit_code}"
fi

exit 0
