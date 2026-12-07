#!/bin/sh
#: Name:        DeleteRecordByIP.sh
#: Purpose:     Deletes Linode DNS record(s) matching a target FQDN and IP address.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       DeleteRecordByIP.sh <fqdn> <target_ip>
#:              DeleteRecordByIP.sh [-h|--help]
#:              Parameters:
#:              $1         [Required] Target Fully Qualified Domain Name (e.g., "://domain.com")
#:              $2         [Required] Target IPv4/IPv6 address whose DNS record(s) should be removed
#:              Environment:
#:              HOME       Resolved automatically from /home/homedir.dat
#:              Dependencies:
#:              - /home/homedir.dat
#:              - ${HOME}/runtime/software.dat
#:              - ${HOME}/utilities/config/ExtractConfigValue.sh
#:              - ${HOME}/services/dns/<DNSCHOICE>/<ORCHESTRATION_TOOL>/get_domains.sh
#:              - ${HOME}/services/dns/<DNSCHOICE>/<ORCHESTRATION_TOOL>/get_record_ids.sh
#:              - ${HOME}/services/dns/<DNSCHOICE>/<ORCHESTRATION_TOOL>/delete_record.sh
#:              - External binaries: cat, echo, grep, cut, awk, jq
#:              Exit Codes:
#:              0          Matching DNS record(s) deleted cleanly (or none found)
#:              1          Missing /home/homedir.dat, missing arguments, missing domain ID, or API/CLI failure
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
	"${ECHO}" "Error: Fully Qualified Domain Name and target IP parameters are required." >&2
	"${ECHO}" "Usage: $0 <fqdn> <target_ip>" >&2
	exit 1
fi

sub_domain="$(${ECHO} "${1}" | ${AWK} -F'.' '{print $1}')"
domain_url="$(${ECHO} "${1}" | ${CUT} -d'.' -f2-)"
target_ip="${2}"

set +e
DNS_CHOICE="$("${extract_config_value_script}" 'DNSCHOICE')"
set -e

if [ -z "${DNS_CHOICE}" ]
then
	"${ECHO}" "Error: Failed to fetch required context variables (DNS_CHOICE)." >&2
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

get_domains_script="${HOME}/services/dns/${DNS_CHOICE}/${orchestration_tool}/get_domains.sh"
get_record_ids_script="${HOME}/services/dns/${DNS_CHOICE}/${orchestration_tool}/get_record_ids.sh"
delete_record_script="${HOME}/services/dns/${DNS_CHOICE}/${orchestration_tool}/delete_record.sh"

set +e
domain_json="$("${get_domains_script}")"
exit_code="$?"
set -e

if [ "${exit_code}" -ne 0 ] || [ -z "${domain_json}" ]
then
	"${ECHO}" "Failed to query cluster domain management catalog or network timeout occurred." >&2
	exit 1
fi

err_msg="$(${ECHO} "${domain_json}" | ${JQ} -r 'if type == "object" and .errors then (.errors | if type == "array" then first.reason elif type == "object" then .reason elif type == "string" and length > 0 then . else empty end) else empty end // empty' 2>/dev/null)"

if [ -n "${err_msg}" ]
then
	"${ECHO}" "Failed to retrieve domains list. Cloud Provider Reason: ${err_msg}" >&2
	exit 1
fi

domain_id=$("${ECHO}" "${domain_json}" | "${JQ}" -r --arg dom "${domain_url}" '.[] | select(.domain == $dom) | .id // empty' 2>/dev/null)

if [ -z "${domain_id}" ]
then
	"${ECHO}" "Domain ID not found matching zone track string pattern: ${domain_url}" >&2
	exit 1
fi

set +e
records_json="$("${get_record_ids_script}" "${domain_id}")"
records_exit_code="$?"
set -e

if [ "${records_exit_code}" -ne 0 ] || [ -z "${records_json}" ]
then
	"${ECHO}" "Failed to retrieve DNS records list for domain '${domain_url}' (ID: ${domain_id})." >&2
	exit 1
fi

records_err_msg="$(${ECHO} "${records_json}" | ${JQ} -r 'if type == "object" and .errors then (.errors | if type == "array" then first.reason elif type == "object" then .reason elif type == "string" and length > 0 then . else empty end) else empty end // empty' 2>/dev/null)"

if [ -n "${records_err_msg}" ]
then
	"${ECHO}" "Failed to retrieve DNS records. Cloud Provider Reason: ${records_err_msg}" >&2
	exit 1
fi

matching_record_ids="$(${ECHO} "${records_json}" | ${JQ} -r --arg sub "${sub_domain}" --arg ip "${target_ip}" '(if type == "object" and has("data") then .data else . end)[] | select(.name == $sub and .target == $ip) | .id // empty')"

if [ -z "${matching_record_ids}" ]
then
	"${ECHO}" "No DNS records found matching '${sub_domain}.${domain_url}' -> '${target_ip}' in zone ${domain_url}." >&2
	exit 0
fi

for record_id in ${matching_record_ids}
do
	set +e
	"${delete_record_script}" "${domain_id}" "${record_id}"
	del_exit_code="$?"
	set -e

	if [ "${del_exit_code}" -ne 0 ]
	then
		"${ECHO}" "Error: Failed to delete DNS record ID ${record_id} from zone ${domain_url}." >&2
		exit 1
	fi

	"${ECHO}" "DNS record ID ${record_id} (${sub_domain}.${domain_url} -> ${target_ip}) successfully deleted from zone ${domain_url}."
done

exit 0
