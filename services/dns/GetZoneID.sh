#!/bin/sh
#: Name:        GetZoneID.sh
#: Purpose:     Routes DNS zone ID retrieval requests to the active DNS provider backend script.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       GetZoneID.sh <zone_name>
#:              GetZoneID.sh [-h|--help]
#:              Parameters:
#:              $1         [Required] Target DNS zone domain name (e.g., "domain.com")
#:              Environment:
#:              HOME       Resolved automatically from /home/homedir.dat
#:              Dependencies:
#:              - /home/homedir.dat
#:              - ${HOME}/utilities/config/ExtractConfigValue.sh
#:              - ${HOME}/services/dns/<DNSCHOICE>/GetZoneID.sh
#:              - External binaries: cat, echo, grep, cut
#:              Exit Codes:
#:              0          DNS zone ID retrieval routed and executed cleanly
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
get_zone_id_script="${HOME}/services/dns/${DNS_CHOICE}/GetZoneID.sh"

if [ -z "${1}" ]
then
	"${ECHO}" "Error: 1 argument is required."  >&2
	"${ECHO}" "Usage: $0 <zone_name>"  >&2
	exit 1
fi

zone_name="${1}"

set +e
DNS_CHOICE="$("${extract_config_value_script}" 'DNSCHOICE')"
set -e

if [ -z "${DNS_CHOICE}" ]
then
	"${ECHO}" "Error: DNS_CHOICE not set" >&2
	exit 1
fi

script_path="${get_zone_id_script}"

if [ ! -f "${script_path}" ]
then
	"${ECHO}" "Error: Script not found at ${script_path}" >&2
	exit 1
fi

if [ ! -x "${script_path}" ]
then
	"${ECHO}" "Error: Script at ${script_path} is not executable." >&2
	exit 1
fi

set +e
"${script_path}" "${zone_name}"
exit_code="$?"
set -e

if [ "${exit_code}" -ne 0 ]
then
	"${ECHO}" "Error: GetZoneID.sh failed with exit code ${exit_code}" >&2
	exit "${exit_code}"
fi

exit 0
