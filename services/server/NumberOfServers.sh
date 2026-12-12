#!/bin/sh
#: Name:        NumberOfServers.sh
#: Purpose:     Routes active server instance count queries by server type/label to the active cloud provider driver.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       NumberOfServers.sh <server_type>
#:              NumberOfServers.sh [-h|--help]
#:              Parameters:
#:              $1         [Required] Server type prefix or unique machine label (e.g., ws-lon1-prod)
#:              Environment:
#:              HOME       Resolved automatically from /home/homedir.dat and exported
#:              Dependencies:
#:              - /home/homedir.dat
#:              - ${HOME}/utilities/config/ExtractConfigValue.sh
#:              - ${HOME}/services/server/<cloudhost>/NumberOfServers.sh
#:              - External binaries: cat, echo, grep, cut
#:              Exit Codes:
#:              0          Active server instance count resolved and printed cleanly
#:              1          Missing /home/homedir.dat, missing argument, missing driver, or provider query failure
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

# Resolve the server toolkit root directory from /home/homedir.dat
if [ -r /home/homedir.dat ]
then
	HOME="$(cat /home/homedir.dat)"
	[ -r "${HOME}/utilities/config/Environment.sh" ] && . "${HOME}/utilities/config/Environment.sh"

	if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
	then
		"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
		exit 0
	fi

	export HOME
else
	echo "Application root configuration file missing at /home/homedir.dat" >&2
	exit 1
fi

extract_config_value_script="${HOME}/utilities/config/ExtractConfigValue.sh"

if [ -z "${HOME}" ] || [ ! -d "${HOME}" ]
then
	"${ECHO}" "Error: Resolved HOME directory '${HOME}' is invalid." >&2
	exit 1
fi

if [ -z "${1}" ]
then
	"${ECHO}" "Error: Server type argument is required." >&2
	"${ECHO}" "Usage: ${0} <server_type>" >&2
	exit 1
fi

server_type="${1}"

extract_script="${extract_config_value_script}"
if [ ! -x "${extract_script}" ]
then
	"${ECHO}" "Error: ExtractConfigValue.sh missing or not executable at ${extract_script}" >&2
	exit 1
fi

set +e
CLOUDHOST="$("${extract_script}" 'CLOUDHOST')"
set -e

if [ -z "${CLOUDHOST}" ]
then
	"${ECHO}" "Error: Failed to retrieve CLOUDHOST configuration value." >&2
	exit 1
fi

number_of_servers_script="${HOME}/services/server/${CLOUDHOST}/NumberOfServers.sh"

if [ ! -f "${number_of_servers_script}" ]
then
	"${ECHO}" "Error: Script not found at ${number_of_servers_script}" >&2
	exit 1
fi

if [ ! -x "${number_of_servers_scripth}" ]
then
	"${ECHO}" "Error: Script at ${number_of_servers_script} is not executable." >&2
	exit 1
fi

exec "${number_of_servers_script}" "${server_type}"
