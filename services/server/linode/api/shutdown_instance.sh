#!/bin/sh
#: Name:        shutdown_instance.sh
#: Purpose:     Issues a graceful ACPI shutdown command to a Linode server instance via the REST API v4.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       shutdown_instance.sh <server_id>
#:              shutdown_instance.sh [-h|--help]
#:              Parameters:
#:              $1         [Required] Unique numeric identifier of the target Linode server instance
#:              Environment:
#:              HOME       Resolved automatically from /home/homedir.dat and exported
#:              Dependencies:
#:              - /home/homedir.dat
#:              - ${HOME}/utilities/config/ExtractConfigValue.sh
#:              - External binaries: cat, echo, printf, grep, cut, sed, curl
#:              Exit Codes:
#:              0          Shutdown request for the server instance accepted by API (JSON body printed to stdout)
#:              1          Missing /home/homedir.dat, invalid server ID, missing TOKEN, or non-2xx API error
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
	"${ECHO}" "Error: Server ID argument is required." >&2
	"${ECHO}" "Usage: ${0} <server_id>" >&2
	exit 1
fi

server_id="${1}"

if ! printf '%s\n' "${server_id}" | "${GREP}" -Eq '^[0-9]+$'
then
	"${ECHO}" "Error: Invalid numeric Linode server ID '${server_id}'." >&2
	exit 1
fi

extract_script="${extract_config_value_script}"
if [ ! -x "${extract_script}" ]
then
	"${ECHO}" "Error: ExtractConfigValue.sh missing or not executable at ${extract_script}" >&2
	exit 1
fi

set +e
TOKEN="$("${extract_script}" 'TOKEN')"
set -e

if [ -z "${TOKEN}" ]
then
	"${ECHO}" "Error: Failed to fetch required context variable (TOKEN)." >&2
	exit 1
fi

if [ ! -x /usr/bin/curl ]
then
	"${ECHO}" "Error: ${CURL} not found or not executable." >&2
	exit 1
fi

set +e
RESPONSE="$(printf 'Authorization: Bearer %s\n' "${TOKEN}" | "${CURL}" -H @- -s --connect-timeout 15 --max-time 60 -X POST "https://api.linode.com/v4/linode/instances/${server_id}/shutdown" -w "\nHTTP_STATUS:%{http_code}")"
set -e

HTTP_CODE="$(printf '%s\n' "${RESPONSE}" | "${GREP}" "HTTP_STATUS:" | "${CUT}" -d':' -f2)"
RESPONSE_BODY="$(printf '%s\n' "${RESPONSE}" | "${SED}" '/HTTP_STATUS:/d')"

case "${HTTP_CODE}" in
	200)
		printf '%s\n' "${RESPONSE_BODY}"
		exit 0
		;;
	400)
		"${ECHO}" "Error 400: Bad Request. The instance may already be in the requested state or misconfigured." >&2
		"${ECHO}" "API Detail: ${RESPONSE_BODY}" >&2
		exit 1
		;;
	401)
		"${ECHO}" "Error 401: Unauthorized. Your authentication TOKEN is invalid or has expired." >&2
		exit 1
		;;
	403)
		"${ECHO}" "Error 403: Forbidden. Token lacks permissions to modify power states on this instance." >&2
		exit 1
		;;
	404)
		"${ECHO}" "Error 404: Not Found. Linode instance ${server_id} does not exist." >&2
		exit 1
		;;
	429)
		"${ECHO}" "Error 429: Rate Limit Exceeded. Back off request frequency." >&2
		exit 1
		;;
	5*)
		"${ECHO}" "Error ${HTTP_CODE}: Linode Gateway or Remote Server Exception." >&2
		exit 1
		;;
	*)
		"${ECHO}" "Error ${HTTP_CODE}: Remote endpoint refused connection or threw an unexpected code." >&2
		"${ECHO}" "API Detail: ${RESPONSE_BODY}" >&2
		exit 1
		;;
esac
