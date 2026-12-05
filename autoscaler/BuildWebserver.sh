#!/bin/sh
#: Name:        BuildWebserver.sh
#: Purpose:     This is where we build out a new webserver machine in response to a scaling event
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
	[ -r "${HOME}/utilities/config/Environment.sh" ] && . "${HOME}/utilities/config/Environment.sh"

	if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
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
install_application_language_script="/home/${SERVER_USER}/runtime/installedsoftware/InstallApplicationLanguage.sh"
initialise_application_configuration_script="/home/${SERVER_USER}/application/configuration/InitialiseApplicationConfiguration.sh"
enforce_permissions_script="/home/${SERVER_USER}/utilities/security/EnforcePermissions.sh"
select_head_file_script="${HOME}/autoscaler/SelectHeadFile.sh"
restart_webserver_script="/home/${SERVER_USER}/services/webserver/RestartWebserver.sh"
double_check_config_script="${HOME}/autoscaler/DoubleCheckConfig.sh"
add_ip_to_dns_script="${HOME}/autoscaler/AddIPToDNS.sh"

set -x

#This function is called whenever the script exits or completes to clean up the monitoring that we have set up
cleanup() {
	if [ -f ${HOME}/runtime/AUTOSCALINGMONITOR:${1} ]
	then
		if [ "${2}" = "successfully" ]
		then
			"${ECHO}" "${0} $(${DATE}): Build no ${1} has been completed ${2}" >> ${HOME}/logs/${logdir}/MonitoringWebserverBuildLog.log
		else
			"${ECHO}" "${0} $(${DATE}): Build no ${1} has been completed unsuccessfully - due to a raised trap condition" >> ${HOME}/logs/${logdir}/MonitoringWebserverBuildLog.log
		fi
		"${RM}" ${HOME}/runtime/AUTOSCALINGMONITOR:${1}
	fi
}

#If we are trying to build a webserver before the toolkit has been fully installed, we don't want to do anything, so exit
if [ "`"${list_from_datastore_script}" "config" "INSTALLED_SUCCESSFULLY"`" = "" ]
then
	exit
fi

buildno="${1}" #This script is passed a buildno as a parameter meaning is this "build 1" or "build 2" or "build n" of a multi webserver build cycle
trap "cleanup ${buildno}" TERM
start=`"${DATE}" +%s`

SIZE="`"${extract_config_value_script}" 'WSSERVERTYPE'`"
REGION="`"${extract_config_value_script}" 'REGION'`"
ALGORITHM="`"${extract_config_value_script}" 'ALGORITHM'`"
CLOUDHOST="`"${extract_config_value_script}" 'CLOUDHOST'`"
BUILD_IDENTIFIER="`"${extract_config_value_script}" 'BUILDIDENTIFIER'`"
SERVER_USER="`"${extract_config_value_script}" 'SERVERUSER'`"
SERVER_USER_PASSWORD="`"${extract_config_value_script}" 'SERVERUSERPASSWORD'`"
SSH_PORT="`"${extract_config_value_script}" 'SSHPORT'`"
NO_REVERSE_PROXIES="`"${extract_config_value_script}" 'NOREVERSEPROXIES'`"
OPTIONS=" -o ConnectTimeout=10 -o ConnectionAttempts=10 -o UserKnownHostsFile=/dev/null -o StrictHostKeyChecking=no "
BUILD_KEY="${HOME}/.ssh/id_${ALGORITHM}_AGILE_DEPLOYMENT_BUILD_KEY_${BUILD_IDENTIFIER}"

SUDO=" DEBIAN_FRONTEND=noninteractive ${ECHO} ${SERVER_USER_PASSWORD} | ${SUDO} -S "

#Setup the webserver name taking into account which autoscaler it belongs to embedded in its name if this is a multi autoscaler deployment
rnd="`${ECHO} ${SERVER_USER} | ${FOLD} -w 4 | ${HEAD} -n 1`"
rnd="${rnd}-`${OPENSSL} rand -base64 32 | ${TR} -cd 'a-zA-Z0-9' | "${CUT}" -b 1-4`"
server_type="ws-${REGION}-${BUILD_IDENTIFIER}"
autoscalerip="`"${get_public_ip_script}"`"
autoscaler_name="`"${get_server_name_script}" ${autoscalerip}`"
autoscaler_no="`${ECHO} ${autoscaler_name} | ${AWK} -F'-' '{print $2}'`"
webserver_name="ws-${REGION}-${BUILD_IDENTIFIER}-${autoscaler_no}-${rnd}"

if [ ! -d ${HOME}/logs/build_webserver ]
then
	"${MKDIR}" -p ${HOME}/logs/build_webserver
fi

log_file="webserver_out_`${DATE} | ${SED} 's/ //g'`"
err_file="webserver_err_`${DATE} | ${SED} 's/ //g'`"

"${ECHO}" "Log file is at: ${HOME}/logs/build_webserver/${log_file}"
"${ECHO}" "Error file is at: ${HOME}/logs/build_webserver/${err_file}"

exec 1>>${HOME}/logs/build_webserver/${log_file}
exec 2>>${HOME}/logs/build_webserver/${err_file}

#Make the cloud-init script for building the webserver live and primed
#/bin/echo "Initialising Cloud Init for webserver ${webserver_name}"
#${HOME}/autoscaler/InitialiseCloudInit.sh

#Actually provision the webserver passing in the name we have set for it as well as what machine type/size it should be
"${provision_server_script}" "${SIZE}" "${webserver_name}"

#Try a few times if something is unsuccessful, generally, it never should be
count="0"
while [ "$?" != "0" ] && [ "${count}" -lt "10" ]
do
	"${SLEEP}" 5
	count="`${EXPR} ${count} + 1`"
	"${provision_server_script}" "${SIZE}" "${webserver_name}"
done

if [ "${count}" = "10" ]
then
	"${ECHO}" "${0} `${DATE}`: Failed to build webserver with name ${webserver_name} - this is most likely an issue with your provider (${CLOUDHOST}) check their status page" >> ${HOME}/logs/${logdir}/MonitoringWebserverBuildLog.log
	"${KILL}" -TERM $$
fi

"${ECHO}" "${0} `${DATE}`: Interrogating for webserver instance being available....if this goes on forever there is a problem"

while [ "`"${is_instance_running_script}" ${webserver_name}`" != "running" ]
do
	"${SLEEP}" 5
done

count="1"
ip=""

"${ECHO}" "${0} `${DATE}`: Attempting to get ip address of webserver ${webserver_name} "

# There is a delay between the server being created and started and it "coming online". The way we can tell it is online is when
# It returns an ip address, so try, several times to retrieve the ip address of the server
# We are prepared to wait a total of 180 seconds for the machine to come online but it should generally be much quicker than that
while ( [ "${ip}" = "" ] || [ "${ip}" = "0.0.0.0" ] ) && [ "${count}" -lt "10" ]
do
	"${SLEEP}" 5
	"${ECHO}" "${0} `${DATE}`: Attempting to get ip address of webserver ${webserver_name} "
	ip="`"${get_server_public_ip_addresses_script}" ${webserver_name}`"
	private_ip="`"${get_server_private_ip_addresses_script}" ${webserver_name}`"
	count="`${EXPR} ${count} + 1`"
done

if [ "${ip}" = "" ] || [ "${private_ip}" = "" ]
then
	#This should never happen, and I am not sure what to do about it if it does. If we don't have an ip address, how can
	#we destroy the machine? I simply exit, therefore.
	"${ECHO}" "${0} $(${DATE}): The webserver didn't come online, no ip address assigned or available, this could be an API availability issue"
	"${KILL}" -TERM $$
else
	"${put_to_datastore_script}" "config" "${ip}" "webserverpublicips/" "local" "no"
	"${put_to_datastore_script}" "config" "${private_ip}" "webserverips/" "local" "no"

	#We still need to worry that the build out of the machine might potentially stall for some unknown reason
	if [ ! -f ${HOME}/runtime/POTENTIAL_STALLED_BUILD:${ip} ]
	then
		"${TOUCH}" ${HOME}/runtime/POTENTIAL_STALLED_BUILD:${ip}
	fi

	"${ECHO}" "${0} $(${DATE}): The webserver has been assigned public ip address ${ip} and private ip address ${private_ip}"
	"${ECHO}" "${0} $(${DATE}): The webserver is now provisioned and I am about to start building it out and installing software"
fi

#We don't know how long the machine will take to configure and build but give it a good bit of time before we get impatient with it
count="1"
"${ECHO}" "${0} `${DATE}`: I am now going to attempt several times to see if the webserver ${server_instance_name} has completed its build process"
"${ECHO}" "${0} `${DATE}`: This will may take as many as 100 attempts depending on how long the webserver takes to build"

while [ "${count}" -lt "171" ] && [ "`${SSH} -q -p ${SSH_PORT} -i ${BUILD_KEY} ${OPTIONS} ${SERVER_USER}@${private_ip} "/usr/bin/test -f /home/${SERVER_USER}/runtime/WEBSERVER_READY && "${ECHO}" 'WEBSERVER_READY'"`" = "" ]
do
	"${SLEEP}" 5
	"${ECHO}" "${0} `${DATE}`: Checking if I consider the webserver with ip address (${private_ip}) to have completed its build process this is attempt ${count}"
	count="`${EXPR} ${count} + 1`"
done

if [ "${count}" = "171" ]
then
	"${ECHO}" "${0} `${DATE}`: A webserver has failed to build after being given a good go at succeeding"
	"${ECHO}" "${0} `${DATE}`: webserver with ip address: ${ip} is being destroyed"
	"${terminate_server_script}" ${ip} ${CLOUDHOST}
	"${KILL}" -TERM $$
fi

#If your application needs any updates to the native firewall then they will be applied here
#${HOME}/services/cloudhost/security/firewall/UpdateNativeFirewall.sh

#If the DBaaS firewall needs to be updated to allow the IP address of our new webserver, this will do it
if [ "`"${extract_config_value_script}" 'DATABASEINSTALLATIONTYPE'`" = "DBaaS" ]
then
	"${adjust_d_baa_s_firewall_script}"
fi

application_language_installed=""
count1="1"
while [ "${application_language_installed}" = "" ] && [ "${count1}" -lt "10" ]
do
	"${ECHO}" "${0} `${DATE}`: testing for application language installation on new webserver, this may take a few attempts this is attempt ${count}"
	application_language_installed="`${SSH} -q -p ${SSH_PORT} -i ${BUILD_KEY} ${OPTIONS} ${SERVER_USER}@${private_ip} "/usr/bin/test -f "${install_application_language_script}" && "${ECHO}" 'APPLICATION_LANGUAGE'"`"
	"${SLEEP}" 5
	count1="`${EXPR} ${count1} + 1`"
done

application_configuration_installed=""
count1="1"
while [ "${application_configuration_installed}" = "" ] && [ "${count1}" -lt "10" ]
do
	"${ECHO}" "${0} `${DATE}`: testing for application configuration installation on new webserver, this is attempt ${count}"
	"${SSH}" -q -p ${SSH_PORT} -i ${BUILD_KEY} ${OPTIONS} ${SERVER_USER}@${private_ip}  "${SUDO} "${initialise_application_configuration_script}""
	application_configuration_installed="`${SSH} -q -p ${SSH_PORT} -i ${BUILD_KEY} ${OPTIONS} ${SERVER_USER}@${private_ip} "/usr/bin/test -f /home/${SERVER_USER}/runtime/INITIAL_CONFIG_SET && "${ECHO}" 'INITIAL_CONFIG_SET'"`"
	"${SLEEP}" 5
	count1="`${EXPR} ${count1} + 1`"
done

"${SSH}" -q -p ${SSH_PORT} -i ${BUILD_KEY} ${OPTIONS} ${SERVER_USER}@${private_ip}  "${SUDO} "${enforce_permissions_script}""

#If we got through to here we simply want to check that the website is online using curl
failedonlinecheck="1"
count="1"
headfile="`"${select_head_file_script}"`"
"${ECHO}" "${0} `${DATE}`: Have set the headfile for curl command to be ${headfile}"
"${ECHO}" "${0} `${DATE}`: the full URL I am checking for is: https://${private_ip}:443/${headfile}"
"${ECHO}" "${0} `${DATE}`: I expect this to take several attempts before the website is considered fully online"

while [ "${count}" -lt "171" ] && [ "${failedonlinecheck}" != "0" ]
do
	"${ECHO}" "${0} `${DATE}`: Peforming online checks using curl (attempt ${count}) for newly built webserver with ip address ${ip} and private ip address ${private_ip}"

	if [ "${failedonlinecheck}" = "1" ]
	then
		if [ "`${CURL} -s -I --max-time 60 --insecure https://${private_ip}:443/${headfile} | ${GREP} -E 'HTTP.*200|HTTP.*301|HTTP.*302|HTTP.*303|200 OK|302 Found|301 Moved Permanently'`" = "" ]
		then
			"${ECHO}" "${0} `${DATE}`: Expecting ${private_ip} to be online, but can't reach it with curl yet....restarting webserver"
			"${SSH}" -q -p ${SSH_PORT} -i ${BUILD_KEY} ${OPTIONS} ${SERVER_USER}@${private_ip}  "${SUDO} "${restart_webserver_script}""
			"${SLEEP}" 5
			count="$((count + 1))"
		else
			"${ECHO}" "${0} $(${DATE}): a new webserver with ip address:${ip} is online that's wicked..."
			failedonlinecheck="0"
		fi
	fi
done

if [ "${count}" != "171" ] && [ "${failedonlinecheck}" = "0" ]
then
	count="0"
	while [ "${count}" -lt "12" ] && [ "`"${double_check_config_script}" ${private_ip}`" = "not ok" ]
	do
		"${SLEEP}" 10
		count="`${EXPR} ${count} + 1`"
	done
	if [ "${count}" = "12" ]
	then
		failedonlinecheck="1"
	fi
fi

if [ "${failedonlinecheck}" = "0" ]
then
	if [ "${NO_REVERSE_PROXIES}" = "0" ]
	then
		"${add_ip_to_dns_script}" ${ip}
	fi
elif [ "${failedonlinecheck}" = "1" ]
then
	"${ECHO}" "${0} `${DATE}`: webserver with ip address: ${ip} failed its online check"
	"${ECHO}" "${0} `${DATE}`: webserver with ip address: ${ip} is being destroyed"
	"${terminate_server_script}" ${ip} ${CLOUDHOST}
fi

#If we are here then we haven't stalled so we can clean that up also if we need to
"${ECHO}" "${0} $(${DATE}): This build hasn't stalled, so, removing file ${HOME}/runtime/POTENTIAL_STALLED_BUILD:${ip}"
if [ -f ${HOME}/runtime/POTENTIAL_STALLED_BUILD:${ip} ]
then
	"${RM}" ${HOME}/runtime/POTENTIAL_STALLED_BUILD:${ip}
fi

if [ ! -d ${HOME}/runtime/scaling/active_scaled_webservers/public_ips ]
then
	"${MKDIR}" -p  ${HOME}/runtime/scaling/active_scaled_webservers/public_ips
fi

"${TOUCH}" ${HOME}/runtime/scaling/active_scaled_webservers/public_ips/${ip}

if [ ! -d  ${HOME}/runtime/scaling/active_scaled_webservers/private_ips ]
then
	"${MKDIR}" -p ${HOME}/runtime/scaling/active_scaled_webservers/private_ips
fi

"${TOUCH}" ${HOME}/runtime/scaling/active_scaled_webservers/private_ips/${private_ip}

#Output how long the build took
end=$("${DATE}" +%s)
runtime="$((end - start))"
"${ECHO}" "${0} This script took $(${DATE} -u -d @${runtime} +\"%T\") to complete and completed at time: $(${DATE})"

trap "cleanup ${buildno} successfully" TERM

"${KILL}" -TERM $$
