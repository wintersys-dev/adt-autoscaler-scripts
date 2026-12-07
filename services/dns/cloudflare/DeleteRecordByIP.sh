#!/bin/sh
#: Name:        DeleteRecordByIP.sh
#: Purpose:     Deletes a Cloudflare DNS record matching a target FQDN and IP address.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       DeleteRecordByIP.sh <website_url> <ip>
#:              DeleteRecordByIP.sh [-h|--help]
#:              Parameters:
#:              $1         [Required] Target website Fully Qualified Domain Name (e.g., "://domain.com")
#:              $2         [Required] Target IPv4/IPv6 address of the DNS record to delete
#:              Environment:
#:              HOME       Resolved automatically from /home/homedir.dat
#:              Dependencies:
#:              - /home/homedir.dat
#:              - ${HOME}/runtime/software.dat
#:              - ${HOME}/utilities/config/ExtractConfigValue.sh
#:              - ${HOME}/services/dns/cloudflare/GetZoneID.sh
#:              - ${HOME}/services/dns/cloudflare/<ORCHESTRATION_TOOL>/get_record_id.sh
#:              - ${HOME}/services/dns/cloudflare/<ORCHESTRATION_TOOL>/delete_record.sh
#:              - External binaries: cat, echo, grep, cut, awk
#:              Exit Codes:
#:              0          Target Cloudflare DNS record successfully deleted
#:              1          Missing /home/homedir.dat, missing arguments, missing zone/record ID, or API failure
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
get_zone_id_script="${HOME}/services/dns/cloudflare/GetZoneID.sh"

if [ -z "${1}" ] || [ -z "${2}" ]
then
	"${ECHO}" "Error: website_url and ip parameters are required." >&2
	"${ECHO}" "Usage: $0 <website_url> <ip>" >&2
	exit 1
fi

website_url="${1}"
ip="${2}"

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

get_record_id_script="${HOME}/services/dns/${DNS_CHOICE}/${orchestration_tool}/get_record_id.sh"
delete_record_script="${HOME}/services/dns/${DNS_CHOICE}/${orchestration_tool}/delete_record.sh"

zone_name="$(${ECHO} "${website_url}" | ${CUT} -d'.' -f2-)"
zone_id="$("${get_zone_id_script}" "${zone_name}")"

if [ -z "${zone_id}" ]
then
	"${ECHO}" "Error: Failed to resolve Cloudflare Zone ID for '${zone_name}'." >&2
	exit 1
fi

set +e
record_id="$("${get_record_id_script}" "${website_url}" "${ip}")"
exit_code="$?"
set -e

if [ "${exit_code}" -ne 0 ] || [ -z "${record_id}" ]
then
	"${ECHO}" "Failed to get record ID for ${website_url} and ip address ${ip}" >&2
	exit 1
fi

set +e
"${delete_record_script}" "${zone_id}" "${record_id}"
exit_code="$?"
set -e

if [ "${exit_code}" -ne 0 ]
then
	"${ECHO}" "Failed to delete record ${record_id} domain ${website_url} for ip address ${ip}" >&2
	exit 1
fi

"${ECHO}" "DNS record successfully deleted: ${website_url}"
exit 0
