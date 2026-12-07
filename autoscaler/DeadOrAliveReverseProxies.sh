#!/bin/sh
#: Name:        DeadOrAliveReverseProxies.sh
#: Purpose:     This will probe remote proxy machines and let us know if they are up or down
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       DeadOrAliveReverseProxies.sh [options]
#:              DeadOrAliveReverseProxies.sh [-h|--help]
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

select_head_file_script="${HOME}/autoscaler/SelectHeadFile.sh"
get_server_public_ip_address_by_private_ip_address_script="${HOME}/services/server/GetServerPublicIPAddressByPrivateIPAddress.sh"
remove_ip_from_dns_script="${HOME}/autoscaler/RemoveIPFromDNS.sh"
send_email_script="${HOME}/services/email/SendEmail.sh"
get_dnsi_ps_script="${HOME}/autoscaler/GetDNSIPs.sh"
add_ip_to_dns_script="${HOME}/autoscaler/AddIPToDNS.sh"
extract_config_value_script="${HOME}/utilities/config/ExtractConfigValue.sh"
get_server_public_ip_addresses_script="${HOME}/services/server/GetServerPublicIPAddresses.sh"

if [ ! -d ${HOME}/logs/dead_or_alive_reverse_proxy ]
then
	"${MKDIR}" -p ${HOME}/logs/dead_or_alive_reverse_proxy
fi

log_file="dead_or_alive_out"
err_file="dead_or_alive_err"

exec 1>>${HOME}/logs/dead_or_alive_reverse_proxy/${log_file}
exec 2>>${HOME}/logs/dead_or_alive_reverse_proxy/${err_file}

#This function is called whenever the script exits or completes to clean up the monitoring that we have set up

probe_by_curl()
{
	ip="${1}"
	
	probecount="0"
	status="down"
	file="$("${select_head_file_script}")"
	while [ "${probecount}" -le "3" ] && [ "${status}" = "down" ]
	do
		if [ "$(${CURL} -s -m 20 --insecure -I "https://${ip}:443/${file}" 2>&1 | ${GREP} "HTTP" | ${GREP} -E "200|301|302|303|authenticate: Basic realm")" != "" ]
		then
			status="up"
		else
			status="down"
			"${SLEEP}" 10
		fi
		probecount="$((probecount + 1))"
	done

	ip="$("${get_server_public_ip_address_by_private_ip_address_script}" ${ip})"
	if [ "${status}" = "down" ]
	then
		"${ECHO}" "${0} $(${DATE}): ReverseProxy ${ip} was found to be offline because it couldn't be contacted using curl"
		"${remove_ip_from_dns_script}" ${ip}
		"${send_email_script}" "IP ADDRESS REMOVED FROM DNS" "IP address of remote proxy IP address (${ip}) removed from DNS system due to an error" "ERROR"
	else
		ips="$("${get_dnsi_ps_script}")"
		if [ "$(${ECHO} ${ips} | ${GREP} ${ip})" = "" ]
		then
			"${add_ip_to_dns_script}" ${ip}
		fi
	fi
}

CLOUDHOST="$("${extract_config_value_script}" 'CLOUDHOST')"
BUILD_IDENTIFIER="$("${extract_config_value_script}" 'BUILDIDENTIFIER')"
REGION="$("${extract_config_value_script}" 'REGION')"
AUTHENTICATOR_TYPE="$("${extract_config_value_script}" 'AUTHENTICATORTYPE')"

if [ "${AUTHENTICATOR_TYPE}" != "wire-guard" ]
then
	dns_ips="$("${get_dnsi_ps_script}")"
	public_ips="$("${get_server_public_ip_addresses_script}" "rp-${REGION}-${BUILD_IDENTIFIER}")"

	for ip in ${dns_ips}
	do
		if [ "$(${ECHO} ${public_ips} | ${GREP} ${ip})" = "" ]
		then
			"${remove_ip_from_dns_script}" ${ip}
		fi
	done

	ips="$("${get_server_public_ip_address_by_private_ip_address_script}" "rp-${REGION}-${BUILD_IDENTIFIER}")"

	for ip in ${ips}
	do
		probe_by_curl ${ip}
	done
fi
