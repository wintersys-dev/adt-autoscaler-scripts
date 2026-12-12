#!/bin/sh
#: Name:        GetServerPublicIPAddressByPrivateIPAddress.sh
#: Purpose:     Routes public IPv4 address discovery by private IPv4 address to the active cloud provider driver.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       GetServerPublicIPAddressByPrivateIPAddress.sh <private_ip>
#:              GetServerPublicIPAddressByPrivateIPAddress.sh [-h|--help]
#:              Parameters:
#:              $1         [Required] Private IPv4 address of the target server instance
#:              Environment:
#:              HOME       Resolved automatically from /home/homedir.dat and exported
#:              Dependencies:
#:              - /home/homedir.dat
#:              - ${HOME}/utilities/config/ExtractConfigValue.sh
#:              - ${HOME}/services/server/<cloudhost>/GetServerPublicIPAddressByPrivateIPAddress.sh
#:              - External binaries: cat, echo, printf, grep, cut
#:              Exit Codes:
#:              0          Public IPv4 address resolved and printed cleanly
#:              1          Missing /home/homedir.dat, invalid IP argument, missing driver, or provider lookup failure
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
	"${ECHO}" "Error: Server private IP address argument is required." >&2
	"${ECHO}" "Usage: ${0} <private_ip>" >&2
	exit 1
fi

server_ip="${1}"

if ! printf '%s\n' "${server_ip}" | "${GREP}" -Eq '^([0-9]{1,3}\.){3}[0-9]{1,3}$'
then
	"${ECHO}" "Error: Invalid IPv4 address format '${server_ip}'." >&2
	exit 1
fi

if [ ! -x "${extract_config_value_script}" ]
then
	"${ECHO}" "Error: ExtractConfigValue.sh missing or not executable at ${extract_config_value_script}" >&2
	exit 1
fi

set +e
CLOUDHOST="$("${extract_config_value_script}" 'CLOUDHOST')"
set -e

if [ -z "${CLOUDHOST}" ]
then
	"${ECHO}" "Error: Failed to retrieve CLOUDHOST configuration value." >&2
	exit 1
fi

get_server_public_ip_address_by_private_ip_address_script="${HOME}/services/server/${CLOUDHOST}/GetServerPublicIPAddressByPrivateIPAddress.sh"

if [ ! -f "${get_server_public_ip_address_by_private_ip_address_script}"" ]
then
	"${ECHO}" "Error: Script not found at ${get_server_public_ip_address_by_private_ip_address_script}"" >&2
	exit 1
fi

if [ ! -x "${get_server_public_ip_address_by_private_ip_address_script}"" ]
then
	"${ECHO}" "Error: Script at ${get_server_public_ip_address_by_private_ip_address_script}" is not executable." >&2
	exit 1
fi

exec "${get_server_public_ip_address_by_private_ip_address_script}"" "${server_ip}"
