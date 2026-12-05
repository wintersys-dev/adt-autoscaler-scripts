#!/bin/sh
#: Name:        list_database.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (list_database.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       list_database.sh [options]
#:              list_database.sh [-h|--help]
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
	echo "Application root configuration file missing at /home/homedir.dat" >&2
	exit 1
fi

extract_config_value_script="${HOME}/utilities/config/ExtractConfigValue.sh"

set +e
TOKEN="$("${extract_config_value_script}" 'TOKEN')"
set -e

if [ -z "${TOKEN}" ]
then
	"${ECHO}" "Error: Failed to fetch required context variables (TOKEN)." >&2
	exit 1
fi

set +e
# Safely route authorized GET actions via standard stream piping to prevent exposure in process trees
RESPONSE=$("${ECHO}" "Authorization: Bearer ${TOKEN}" | "${CURL}" -H @- -s "https://api.linode.com/v4/databases/postgresql/instances" -w "\nHTTP_STATUS:%{http_code}")
set -e

unset TOKEN

# Extract the HTTP status code (e.g., 200, 404, 401) using strict POSIX filtering
HTTP_CODE=$("${ECHO}" "$RESPONSE" | "${GREP}" "HTTP_STATUS:" | "${CUT}" -d':' -f2)

# Extract the raw JSON response body by dropping the status delimiter line
RESPONSE_BODY=$("${ECHO}" "$RESPONSE" | "${SED}" '/HTTP_STATUS:/d')

# Evaluate the API response code using strict POSIX structural matching
case "${HTTP_CODE}" in
	200)
		# Streams the verified PostgreSQL database JSON inventory back to stdout
		"${ECHO}" "${RESPONSE_BODY}"  | "${JQ}" '.data'
		exit 0
		;;
	400)
		"${ECHO}" "Error 400: Bad Request. Check syntax or target endpoint schema." >&2
		"${ECHO}" "API Detail: ${RESPONSE_BODY}" >&2
		exit 1
		;;
	401)
		"${ECHO}" "Error 401: Unauthorized. Your authentication TOKEN is invalid or has expired." >&2
		exit 1
		;;
	403)
		"${ECHO}" "Error 403: Forbidden. Token lacks permissions to list managed PostgreSQL databases." >&2
		exit 1
		;;
	404)
		"${ECHO}" "Error 404: Not Found. Managed PostgreSQL database endpoint unavailable." >&2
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

exit 0
