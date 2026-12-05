#!/bin/sh
#: Name:        DestroyServer.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (DestroyServer.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       DestroyServer.sh [options]
#:              DestroyServer.sh [-h|--help]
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

fi

get_server_private_ip_address_by_ip_script="${HOME}/services/server/GetServerPrivateIPAddressByIP.sh"
delete_from_datastore_script="${HOME}/services/datastore/config/wrapper/DeleteFromDatastore.sh"

export HOME="$(cat /home/homedir.dat)"

server_ip="${1}"
private_server_ip="$("${get_server_private_ip_address_by_ip_script}" ${server_ip})"

export VULTR_API_KEY="$(${LS} ${HOME}/.config/VULTRAPIKEY:* | ${AWK} -F':' '{print $NF}')"

if [ "${server_ip}" != "" ]
then
	server_id="$(${VULTR} instance list -o json | ${JQ} -r '.instances[] | select (.main_ip == "'${server_ip}'").id')"

	if [ "${server_id}" = "" ]
	then
		server_id="$(${VULTR} instance list -o json | ${JQ} -r '.instances[] | select (.internal_ip == "'${server_ip}'").id')"
	fi

	"${VULTR}" instance delete ${server_id}

	"${delete_from_datastore_script}" "config"  "webserverips/${private_server_ip}"
	"${delete_from_datastore_script}" "config"  "webserverpublicips/${server_ip}"

	if [ -f ${HOME}/runtime/POTENTIAL_STALLED_BUILD:${server_ip} ]
	then
		"${RM}" ${HOME}/runtime/POTENTIAL_STALLED_BUILD:${server_ip}
	fi
fi
