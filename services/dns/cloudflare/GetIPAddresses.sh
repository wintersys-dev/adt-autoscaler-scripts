#!/bin/sh
#: Name:        GetIPAddresses.sh
#: Purpose:     Retrieves active target IP addresses associated with a given Cloudflare DNS FQDN.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       GetIPAddresses.sh <fqdn>
#:              GetIPAddresses.sh [-h|--help]
#:              Parameters:
#:              $1         [Required] Target Fully Qualified Domain Name (e.g., "://domain.com")
#:              Environment:
#:              HOME       Resolved automatically from /home/homedir.dat
#:              Dependencies:
#:              - /home/homedir.dat
#:              - ${HOME}/runtime/software.dat
#:              - ${HOME}/utilities/config/ExtractConfigValue.sh
#:              - ${HOME}/services/dns/cloudflare/<ORCHESTRATION_TOOL>/get_ip_addresses.sh
#:              - External binaries: cat, echo, grep, cut, awk
#:              Exit Codes:
#:              0          Target DNS IP addresses successfully retrieved and printed to stdout
#:              1          Missing /home/homedir.dat, missing arguments, missing config, or API failure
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

if [ -z "${1}" ]
then
	"${ECHO}" "Error: Fully Qualified Domain Name is required." >&2
	"${ECHO}" "Usage: $0 <fqdn>" >&2
	exit 1
fi

website_url="${1}"

set +e
DNS_CHOICE="$("${extract_config_value_script}" 'DNSCHOICE')"
set -e

if [ -z "${DNS_CHOICE}" ]
then
	"${ECHO}" "Error: Failed to fetch required context variable (DNSCHOICE)." >&2
	exit 1
fi

software_file="${HOME}/runtime/software.dat"
if [ ! -f "${software_file}" ] || [ ! -r "${software_file}" ]
then
	"${ECHO}" "Error: Cannot read software configuration file at ${software_file}" >&2
	exit 1
fi

orchestration_tool="$(${AWK} -F':' '/^ORCHESTRATION_TOOL:/ {print $NF}' "${software_file}")"

if [ -z "${orchestration_tool}" ]
then
	"${ECHO}" "Error: ORCHESTRATION_TOOL not found in ${software_file}" >&2
	exit 1
fi

if [ ! -d "${HOME}/services/dns/${DNS_CHOICE}/${orchestration_tool}" ]
then
	orchestration_tool="api"
fi

get_ip_addresses_script="${HOME}/services/dns/${DNS_CHOICE}/${orchestration_tool}/get_ip_addresses.sh"

set +e
"${get_ip_addresses_script}" "${website_url}"
exit_code="$?"
set -e

if [ "${exit_code}" -ne 0 ]
then
	"${ECHO}" "Failed to get ip addresses for domain ${website_url}" >&2
	exit 1
fi

exit 0
