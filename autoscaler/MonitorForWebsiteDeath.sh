#!/bin/sh
#: Name:        MonitorForWebsiteDeath.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (MonitorForWebsiteDeath.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       MonitorForWebsiteDeath.sh [options]
#:              MonitorForWebsiteDeath.sh [-h|--help]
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

HOME="$(cat /home/homedir.dat)"
[ -r "${HOME}/utilities/config/Environment.sh" ] && . "${HOME}/utilities/config/Environment.sh"

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

extract_config_value_script="${HOME}/utilities/config/ExtractConfigValue.sh"
select_head_file_script="${HOME}/autoscaler/SelectHeadFile.sh"
get_server_public_ip_address_by_private_ip_address_script="${HOME}/services/server/GetServerPublicIPAddressByPrivateIPAddress.sh"
check_website_online_status_script="${HOME}/utilities/status/CheckWebsiteOnlineStatus.sh"
remove_ip_from_dns_script="${HOME}/autoscaler/RemoveIPFromDNS.sh"
terminate_server_script="${HOME}/services/server/TerminateServer.sh"
check_config_value_script="${HOME}/utilities/config/CheckConfigValue.sh"
adjust_d_baa_s_firewall_script="${HOME}/services/dbaas/AdjustDBaaSFirewall.sh"
get_dnsi_ps_script="${HOME}/autoscaler/GetDNSIPs.sh"
add_ip_to_dns_script="${HOME}/autoscaler/AddIPToDNS.sh"



CLOUDHOST="$("${extract_config_value_script}" 'CLOUDHOST')"

check_if_webserver_online()
{
	active_webserver_ip="${1}"
	headfile="$("${select_head_file_script}")"
	active_webserver_public_ip="$("${get_server_public_ip_address_by_private_ip_address_script}" ${active_webserver_ip})"

	count="0"
	while [ "${count}" -lt "5" ] && [ "$("${check_website_online_status_script}" ${active_webserver_ip}/${headfile})" = "failure" ]
	do
		count="$((count + 1))"
	done
	online="success"
	if [ "${count}" != "0" ] && [ "$("${check_website_online_status_script}" ${active_webserver_ip}/${headfile})" = "failure" ]
	then

		active_webserver_public_ip="$("${get_server_public_ip_address_by_private_ip_address_script}" ${active_webserver_ip})"

		"${TOUCH}" ${HOME}/runtime/scaling/active_scaled_webservers/termination_attempts.dat

		no_termination_attempts="$(${GREP} "${active_webserver_public_ip}" ${HOME}/runtime/scaling/active_scaled_webservers/termination_attempts.dat | ${WC} -l)"

		if [ "${no_termination_attempts}" = "3" ]
		then
			"${SED}" -i "/${active_webserver_public_ip}/d" ${HOME}/runtime/scaling/active_scaled_webservers/termination_attempts.dat
			if [ -f ${HOME}/runtime/scaling/active_scaled_webservers/public_ips/${active_webserver_public_ip} ]
			then
				"${RM}" ${HOME}/runtime/scaling/active_scaled_webservers/public_ips/${active_webserver_public_ip}
			fi

			if [ -f ${HOME}/runtime/scaling/active_scaled_webservers/private_ips/${active_webserver_ip} ]
			then
				"${RM}" ${HOME}/runtime/scaling/active_scaled_webservers/private_ips/${active_webserver_ip}
			fi
			"${remove_ip_from_dns_script}" ${active_webserver_public_ip}
			"${terminate_server_script}" ${active_webserver_public_ip}

			if [ "$("${extract_config_value_script}" 'DATABASEINSTALLATIONTYPE')" = "DBaaS" ] && [ "$("${check_config_value_script}" BUILDMACHINEVPC:0)" = "1" ]
			then
				"${adjust_d_baa_s_firewall_script}" ${public_ip_address}
			fi
		else
			"${ECHO}" "${active_webserver_public_ip}" >> ${HOME}/runtime/scaling/active_scaled_webservers/termination_attempts.dat
		fi
		online="failure"
	fi

	if [ "${online}" = "success" ]
	then
		dns_ips="$("${get_dnsi_ps_script}")"
		if [ "$(${ECHO} ${dns_ips} | ${GREP} ${active_webserver_public_ip})" = "" ]
		then
			"${add_ip_to_dns_script}" ${active_webserver_public_ip}
		fi
	fi
}

for stall_file in "${HOME}/runtime/POTENTIAL_STALLED_BUILD:"*
do
	if [ -f "${stall_file}" ]
	then
		stalled_webserver_build_ips="$(${FIND} ${HOME}/runtime/POTENTIAL_STALLED_BUILD:* -mmin +30 -type f | ${AWK} -F':' '{print $NF}')"

		#Any machine that takes longer than 30 minutes to build is considered a stalled build and should be destroyed
		for stalled_webserver_build_ip in ${stalled_webserver_build_ips}
		do
			"${terminate_server_script}" ${stalled_webserver_build_ip}
			break
		done
	fi
done

active_webserver_ips="$(${LS} ${HOME}/runtime/scaling/active_scaled_webservers/private_ips)"
for active_webserver_ip in ${active_webserver_ips}
do
	check_if_webserver_online ${active_webserver_ip} &
	pids="${pids} $!"
	"${SLEEP}" 5

	for pid in ${pids}
	do
		wait ${pid}
	done

	if [ -f ${HOME}/runtime/WEBSITE_MONITORING_ACTIVE ]
	then
		"${RM}" ${HOME}/runtime/WEBSITE_MONITORING_ACTIVE
	fi
done
