#!/bin/sh
#: Name:        BuildWebserver.sh
#: Purpose:     Build out a new webserver machine on scaling event
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       BuildWebserver.sh [options]
#:              BuildWebserver.sh [-h|--help]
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
	if [ -r "${HOME}/utilities/config/Environment.sh" ]
	then
		. "${HOME}/utilities/config/Environment.sh"
	fi

	if [ "${1:-}" = "-h" ] || [ "${1:-}" = "--help" ]
	then
		"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
		exit 0
	fi
fi

list_from_datastore_script="${HOME}/services/datastore/operations/ListFromDatastore.sh"
extract_config_value_script="${HOME}/utilities/config/ExtractConfigValue.sh"
get_public_ip_script="${HOME}/utilities/processing/GetPublicIP.sh"
get_server_name_script="${HOME}/services/server/GetServerName.sh"
provision_server_script="${HOME}/services/server/ProvisionServer.sh"
is_instance_running_script="${HOME}/services/server/IsInstanceRunning.sh"
get_server_public_ip_addresses_script="${HOME}/services/server/GetServerPublicIPAddresses.sh"
get_server_private_ip_addresses_script="${HOME}/services/server/GetServerPrivateIPAddresses.sh"
put_to_datastore_script="${HOME}/services/datastore/operations/PutToDatastore.sh"
terminate_server_script="${HOME}/services/server/TerminateServer.sh"
adjust_d_baa_s_firewall_script="${HOME}/services/dbaas/AdjustDBaaSFirewall.sh"
select_head_file_script="${HOME}/autoscaler/SelectHeadFile.sh"
double_check_config_script="${HOME}/autoscaler/DoubleCheckConfig.sh"
add_ip_to_dns_script="${HOME}/autoscaler/AddIPToDNS.sh"

set -x

cleanup() {
	mon_file="${HOME}/runtime/AUTOSCALINGMONITOR:${1}"
	log_file_path="${HOME}/logs/${logdir}/MonitoringWebserverBuildLog.log"
	if [ -f "${mon_file}" ]
	then
		if [ "${2:-}" = "successfully" ]
		then
			"${ECHO}" "${0} $("$DATE"): Build no ${1} completed ${2}" \
				>> "${log_file_path}"
		else
			"${ECHO}" "${0} $("$DATE"): Build no ${1} failed (trap)" \
				>> "${log_file_path}"
		fi
		"${RM}" "${mon_file}"
	fi
}
if [ -z "$("$list_from_datastore_script" config INSTALLED_SUCCESSFULLY)" ]
then
	exit 0
fi

buildno="${1}"
trap 'cleanup "${buildno}"' TERM
start=$("$DATE" +%s)

SIZE=$("$extract_config_value_script" WSSERVERTYPE)
REGION=$("$extract_config_value_script" REGION)
ALGORITHM=$("$extract_config_value_script" ALGORITHM)
CLOUDHOST=$("$extract_config_value_script" CLOUDHOST)
BUILD_IDENTIFIER=$("$extract_config_value_script" BUILDIDENTIFIER)
SERVER_USER=$("$extract_config_value_script" SERVERUSER)
SERVER_USER_PASSWORD=$("$extract_config_value_script" SERVERUSERPASSWORD)
SSH_PORT=$("$extract_config_value_script" SSHPORT)
NO_REVERSE_PROXIES=$("$extract_config_value_script" NOREVERSEPROXIES)

install_application_language_script="/home/${SERVER_USER}/runtime/installedsoftware/InstallApplicationLanguage.sh"
initialise_application_configuration_script="/home/${SERVER_USER}/application/configuration/InitialiseApplicationConfiguration.sh"
enforce_permissions_script="/home/${SERVER_USER}/utilities/security/EnforcePermissions.sh"
restart_webserver_script="/home/${SERVER_USER}/services/webserver/RestartWebserver.sh"

OPTIONS="-o ConnectTimeout=10 -o ConnectionAttempts=10"
OPTIONS="${OPTIONS} -o UserKnownHostsFile=/dev/null -o StrictHostKeyChecking=no"
BUILD_KEY="${HOME}/.ssh/id_${ALGORITHM}_AGILE_DEPLOYMENT_BUILD_KEY_${BUILD_IDENTIFIER}"
SUDO="DEBIAN_FRONTEND=noninteractive ${ECHO} ${SERVER_USER_PASSWORD} | ${SUDO} -S"

rnd=$("${PRINTF}" '%s\n' "${SERVER_USER}" | "$FOLD" -w 4 | "$HEAD" -n 1)
rnd="${rnd}-$("$OPENSSL" rand -base64 32 | "$TR" -cd 'a-zA-Z0-9' | "$CUT" -b 1-4)"
autoscalerip=$("$get_public_ip_script")
autoscaler_name=$("$get_server_name_script" "${autoscalerip}")
autoscaler_no=$("${PRINTF}" '%s\n' "${autoscaler_name}" | "$AWK" -F'-' '{print $2}')
webserver_name="ws-${REGION}-${BUILD_IDENTIFIER}-${autoscaler_no}-${rnd}"

if [ ! -d "${HOME}/logs/build_webserver" ]
then
	"${MKDIR}" -p "${HOME}/logs/build_webserver"
fi

log_file="webserver_out_$("$DATE" | "$SED" 's/ //g')"
err_file="webserver_err_$("$DATE" | "$SED" 's/ //g')"

"${ECHO}" "Log file is at: ${HOME}/logs/build_webserver/${log_file}"
"${ECHO}" "Error file is at: ${HOME}/logs/build_webserver/${err_file}"

exec 1>>"${HOME}/logs/build_webserver/${log_file}"
exec 2>>"${HOME}/logs/build_webserver/${err_file}"

count="0"
while [ "${count}" -lt 10 ]
do
	if "$provision_server_script" "${SIZE}" "${webserver_name}"
	then
		break
	fi
	"${SLEEP}" 5
	count=$((count + 1))
done

if [ "${count}" -eq 10 ]
then
	"${ECHO}" "${0} $("$DATE"): Failed to build ${webserver_name} (${CLOUDHOST})" \
		>> "${HOME}/logs/${logdir}/MonitoringWebserverBuildLog.log"
	"${KILL}" -TERM $$
fi
"${ECHO}" "${0} $("$DATE"): Interrogating for webserver availability..."

while [ "$("$is_instance_running_script" "${webserver_name}")" != "running" ]
do
	"${SLEEP}" 5
done

count="1"
ip=""
private_ip=""

while { [ -z "${ip}" ] || [ "${ip}" = "0.0.0.0" ]; } && [ "${count}" -lt 10 ]
do
	"${SLEEP}" 5
	"${ECHO}" "${0} $("$DATE"): Attempting to get IP of ${webserver_name}"
	ip=$("$get_server_public_ip_addresses_script" "${webserver_name}")
	private_ip=$("$get_server_private_ip_addresses_script" "${webserver_name}")
	count=$((count + 1))
done

if [ -z "${ip}" ] || [ -z "${private_ip}" ]
then
	"${ECHO}" "${0} $("$DATE"): Webserver didn't come online, no IP assigned"
	"${KILL}" -TERM $$
else
	"${put_to_datastore_script}" "config" "${ip}" "webserverpublicips/" "local" "no"
	"${put_to_datastore_script}" "config" "${private_ip}" "webserverips/" "local" "no"

	if [ ! -f "${HOME}/runtime/POTENTIAL_STALLED_BUILD:${ip}" ]
	then
		"${TOUCH}" "${HOME}/runtime/POTENTIAL_STALLED_BUILD:${ip}"
	fi

	"${ECHO}" "${0} $("$DATE"): Assigned public IP ${ip}, private IP ${private_ip}"
fi

count="1"
ready_cmd="/usr/bin/test -f /home/${SERVER_USER}/runtime/WEBSERVER_READY && ${ECHO} READY"

while [ "${count}" -lt 171 ] && [ -z "$("$SSH" -q -p "${SSH_PORT}" -i "${BUILD_KEY}" ${OPTIONS} "${SERVER_USER}@${private_ip}" "${ready_cmd}")" ]
do
	"${SLEEP}" 5
	"${ECHO}" "${0} $("$DATE"): Checking build completion (attempt ${count})"
	count=$((count + 1))
done

if [ "${count}" -eq 171 ]
then
	"${ECHO}" "${0} $("$DATE"): Build timed out; destroying ${ip}"
	"${terminate_server_script}" "${ip}" "${CLOUDHOST}"
	"${KILL}" -TERM $$
fi

if [ "$("$extract_config_value_script" DATABASEINSTALLATIONTYPE)" = "DBaaS" ]
then
	"${adjust_d_baa_s_firewall_script}"
fi

application_language_installed=""
count1="1"
lang_cmd="/usr/bin/test -f ${install_application_language_script} && ${ECHO} OK"

while [ -z "${application_language_installed}" ] && [ "${count1}" -lt 10 ]
do
	"${ECHO}" "${0} $("$DATE"): Checking app language (attempt ${count1})"
	application_language_installed=$("$SSH" -q -p "${SSH_PORT}" -i "${BUILD_KEY}" ${OPTIONS} "${SERVER_USER}@${private_ip}" "${lang_cmd}")
	"${SLEEP}" 5
	count1=$((count1 + 1))
done

application_configuration_installed=""
count1="1"
cfg_cmd="/usr/bin/test -f /home/${SERVER_USER}/runtime/INITIAL_CONFIG_SET && ${ECHO} OK"

while [ -z "${application_configuration_installed}" ] && [ "${count1}" -lt 10 ]
do
	"${ECHO}" "${0} $("$DATE"): Checking app config (attempt ${count1})"
	"$SSH" -q -p "${SSH_PORT}" -i "${BUILD_KEY}" ${OPTIONS} "${SERVER_USER}@${private_ip}" "${SUDO} ${initialise_application_configuration_script}"
	application_configuration_installed=$("$SSH" -q -p "${SSH_PORT}" -i "${BUILD_KEY}" ${OPTIONS} "${SERVER_USER}@${private_ip}" "${cfg_cmd}")
	"${SLEEP}" 5
	count1=$((count1 + 1))
done

"$SSH" -q -p "${SSH_PORT}" -i "${BUILD_KEY}" ${OPTIONS} "${SERVER_USER}@${private_ip}" "${SUDO} ${enforce_permissions_script}"
failedonlinecheck="1"
count="1"
headfile=$("$select_head_file_script")
target_url="https://${private_ip}:443/${headfile}"
http_regex='HTTP.*200|HTTP.*301|HTTP.*302|HTTP.*303|200 OK|302 Found|301 Moved Permanently'

"${ECHO}" "${0} $("$DATE"): Checking URL ${target_url}"

while [ "${count}" -lt 171 ] && [ "${failedonlinecheck}" != "0" ]
do
	"${ECHO}" "${0} $("$DATE"): Online check attempt ${count} for ${ip}"

	if ! "$CURL" -s -I --max-time 60 --insecure "${target_url}" | "$GREP" -Eq "${http_regex}"
	then
		"${ECHO}" "${0} $("$DATE"): Restarting webserver on ${private_ip}"
		"$SSH" -q -p "${SSH_PORT}" -i "${BUILD_KEY}" ${OPTIONS} "${SERVER_USER}@${private_ip}" "${SUDO} ${restart_webserver_script}"
		"${SLEEP}" 5
		count=$((count + 1))
	else
		"${ECHO}" "${0} $("$DATE"): Webserver ${ip} is online"
		failedonlinecheck="0"
	fi
done

if [ "${count}" -ne 171 ] && [ "${failedonlinecheck}" = "0" ]
then
	count="0"
	while [ "${count}" -lt 12 ] && [ "$("$double_check_config_script" "${private_ip}")" = "not ok" ]
	do
		"${SLEEP}" 10
		count=$((count + 1))
	done
	if [ "${count}" -eq 12 ]
	then
		failedonlinecheck="1"
	fi
fi

if [ "${failedonlinecheck}" = "0" ]
then
	if [ "${NO_REVERSE_PROXIES}" = "0" ]
	then
		"${add_ip_to_dns_script}" "${ip}"
	fi
elif [ "${failedonlinecheck}" = "1" ]
then
	"${ECHO}" "${0} $("$DATE"): ${ip} failed online check; destroying"
	"${terminate_server_script}" "${ip}" "${CLOUDHOST}"
fi

if [ -f "${HOME}/runtime/POTENTIAL_STALLED_BUILD:${ip}" ]
then
	"${RM}" "${HOME}/runtime/POTENTIAL_STALLED_BUILD:${ip}"
fi

pub_dir="${HOME}/runtime/scaling/active_scaled_webservers/public_ips"
priv_dir="${HOME}/runtime/scaling/active_scaled_webservers/private_ips"

[ ! -d "${pub_dir}" ] && "${MKDIR}" -p "${pub_dir}"
"${TOUCH}" "${pub_dir}/${ip}"

[ ! -d "${priv_dir}" ] && "${MKDIR}" -p "${priv_dir}"
"${TOUCH}" "${priv_dir}/${private_ip}"

end=$("$DATE" +%s)
runtime=$((end - start))
"${ECHO}" "${0} Took $("$DATE" -u -d "@${runtime}" +"%T") at $("$DATE")"

trap 'cleanup "${buildno}" successfully' TERM

"${KILL}" -TERM $$

