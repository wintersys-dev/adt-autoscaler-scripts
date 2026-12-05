#!/bin/sh
#: Name:        PurgeWebserverIPFromProxy.sh
#: Purpose:     Purges a webserver IP from a Remote Proxy if the webserver has been shutdown according
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       PurgeWebserverIPFromProxy.sh [options]
#:              PurgeWebserverIPFromProxy.sh [-h|--help]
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

extract_config_value_script="${HOME}/utilities/config/ExtractConfigValue.sh"
get_server_private_ip_addresses_script="${HOME}/services/server/GetServerPrivateIPAddresses.sh"
remove_old_ip_from_reverse_proxy_ip_list_script="/home/${SERVER_USER}/services/webserver/configuration/reverseproxy/RemoveOldIPFromReverseProxyIPList.sh"
delete_from_datastore_script="${HOME}/services/datastore/config/wrapper/DeleteFromDatastore.sh"

export HOME="$(cat /home/homedir.dat)"
SSH_PORT="$("${extract_config_value_script}" 'SSHPORT')"
CLOUDHOST="$("${extract_config_value_script}" 'CLOUDHOST')"
ALGORITHM="$("${extract_config_value_script}" 'ALGORITHM')"
BUILD_IDENTIFIER="$("${extract_config_value_script}" 'BUILDIDENTIFIER')"
BUILD_KEY="${HOME}/.ssh/id_${ALGORITHM}_AGILE_DEPLOYMENT_BUILD_KEY_${BUILD_IDENTIFIER}"
OPTIONS=" -o ConnectTimeout=10 -o ConnectionAttempts=10 -o UserKnownHostsFile=/dev/null -o StrictHostKeyChecking=no "
SERVER_USER="$("${extract_config_value_script}" 'SERVERUSER')"
SERVER_USER_PASSWORD="$("${extract_config_value_script}" 'SERVERUSERPASSWORD')"
SUDO=" DEBIAN_FRONTEND=noninteractive ${ECHO} ${SERVER_USER_PASSWORD} | ${SUDO} -S "

webserver_ip="${1}"

proxy_ip_addresses="$("${get_server_private_ip_addresses_script}" "rp-")"

for ip_address in ${proxy_ip_addresses}
do
	"${SSH}" -q -p ${SSH_PORT} -i ${BUILD_KEY} ${OPTIONS} ${SERVER_USER}@${ip_address} "${SUDO} "${remove_old_ip_from_reverse_proxy_ip_list_script}" ${webserver_ip}"
done

"${delete_from_datastore_script}" "config"  "webserverips/${webserver_ip}"
