#!/bin/sh
#: Name:        DeleteRecord.sh
#: Purpose:     Deletes an active DNS record entry from a specified Linode domain zone.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       DeleteRecord.sh <record_id> <fqdn>
#:              DeleteRecord.sh [-h|--help]
#:              Parameters:
#:              $1         [Required] Unique platform identifier ID of the target DNS record
#:              $2         [Required] Fully Qualified Domain Name context (e.g., "://domain.com")
#:              Environment:
#:              HOME       Resolved automatically from /home/homedir.dat
#:              Dependencies:
#:              - /home/homedir.dat
#:              - ${HOME}/runtime/software.dat
#:              - ${HOME}/utilities/config/ExtractConfigValue.sh
#:              - ${HOME}/services/dns/linode/<ORCHESTRATION_TOOL>/get_domains.sh
#:              - ${HOME}/services/dns/linode/<ORCHESTRATION_TOOL>/delete_record.sh
#:              - External binaries: cat, echo, grep, cut, awk, jq
#:              Exit Codes:
#:              0          Target DNS record successfully deleted and verified
#:              1          Missing /home/homedir.dat, missing arguments, missing domain ID, or API failure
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
	"${ECHO}" "Error: Record ID and Fully Qualified Domain Name parameters are required." >&2
	"${ECHO}" "Usage: $0 <record_id> <fqdn>" >&2
	exit 1
fi

record_id="${1}"
domain_url="$(${ECHO} "${2}" | ${CUT} -d'.' -f2-)"

set +e
DNS_CHOICE="$("${extract_config_value_script}" 'DNSCHOICE')"
set -e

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

get_domains_script="${HOME}/services/dns/linode/${orchestration_tool}/get_domains.sh"
delete_record_script="${HOME}/services/dns/linode/${orchestration_tool}/delete_record.sh"

set +e
domain_json="$("${get_domains_script}")"
exit_code="$?"
set -e

if [ "${exit_code}" -ne 0 ] || [ -z "${domain_json}" ]
then
	"${ECHO}" "Failed to query domain management catalog or network timeout occurred." >&2
	exit 1
fi

if "${ECHO}" "${domain_json}" | "${JQ}" -e '.errors' >/dev/null 2>&1
then
	err_msg="$(${ECHO} "${domain_json}" | ${JQ} -r '.errors.reason // "Unknown API error parameters."')"
	"${ECHO}" "Failed to retrieve domains list. Cloud Provider Reason: ${err_msg}" >&2
	exit 1
fi

domain_id=$("${ECHO}" "${domain_json}" | "${JQ}" -r --arg dom "${domain_url}" '.[] |select(.domain == $dom) | .id // empty' 2>/dev/null)

if [ -z "${domain_id}" ]
then
	"${ECHO}" "Domain ID not found matching zone track string pattern: ${domain_url}" >&2
	exit 1
fi

set +e
delete_response="$("${delete_record_script}" "${domain_id}" "${record_id}")"
delete_exit_code="$?"
set -e

if [ "${delete_exit_code}" -ne 0 ]
then
	"${ECHO}" "Failed to delete record from DNS system (Network/Curl infrastructure execution error)." >&2
	exit 1
fi

if [ -n "${delete_response}" ] && "${ECHO}" "${delete_response}" | "${JQ}" -e '.errors' >/dev/null 2>&1
then
	delete_err_msg="$(${ECHO} "${delete_response}" | ${JQ} -r '.errors.reason // "Unknown DNS payload entry validation error."')"
	"${ECHO}" "Failed to delete record from DNS system. Cloud Provider Reason: ${delete_err_msg}" >&2
	exit 1
fi

"${ECHO}" "DNS record ID ${record_id} successfully deleted from zone ${domain_url}."
exit 0
