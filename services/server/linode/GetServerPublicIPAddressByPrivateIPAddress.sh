#!/bin/sh
#: Name:        GetServerPublicIPAddressByPrivateIPAddress.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (GetServerPublicIPAddressByPrivateIPAddress.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       GetServerPublicIPAddressByPrivateIPAddress.sh [options]
#:              GetServerPublicIPAddressByPrivateIPAddress.sh [-h|--help]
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

# Resolve BUILD_HOME baseline layout securely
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

# Input validation
if [ -z "${1}" ]
then
	"${ECHO}" "Error: Server ip argument is required." >&2
	"${ECHO}" "Usage: $0 <server_ip>" >&2
	exit 1
fi

server_ip="${1}"

set +e
#TOKEN="$(${HOME}/utilities/config/ExtractConfigValue.sh 'TOKEN')"
REGION="$("${extract_config_value_script}" 'REGION')"
set -e

software_file="${HOME}/runtime/software.dat"
if [ ! -f "${software_file}" ] || [ ! -r "${software_file}" ]
then
	"${ECHO}" "Error: Cannot read software configuration file at ${software_file}"  >&2
	exit 1
fi

orchestration_tool="$(${AWK} -F':' '/^ORCHESTRATION_TOOL:/ {print $NF}' "${software_file}" 2>/dev/null | "${TR}" -d ' ')"

if [ -z "${orchestration_tool}" ]
then
	"${ECHO}" "Error: ORCHESTRATION_TOOL not found in ${software_file}"  >&2
	exit 1
fi

get_vpc_ips_script="${HOME}/services/server/linode/${orchestration_tool}/get_vpc_ips.sh"

# Temporary disable set -e to evaluate curl transaction pipeline failures manually
set +e
response="$("${get_vpc_ips_script}" "${REGION}")"
curl_status="$?"
set -e

if [ "${curl_status}" -eq 0 ] && [ -n "${response}" ]
then
	output="$(${ECHO} "${response}" | ${JQ} -r --arg ip "${server_ip}" '.[] | select(.address == $ip).nat_1_1')"

	if [ -z "${output}" ] || [ "${output}" = "null" ]
	# Ensure a valid NAT string was found
	then
		"${ECHO}" "Error: No matching public IP address found for server ip ${server_ip}."  >&2
		exit 1
	else
		"${ECHO}" "${output}"
	fi
else
	"${ECHO}" "Network request failed. Check your API token or URL."  >&2
	exit 1
fi

exit 0
