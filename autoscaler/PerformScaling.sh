#!/bin/sh
#: Name:        PerformScaling.sh
#: Purpose:     This script will create Webservers up to the defined number of webservers
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       PerformScaling.sh [options]
#:              PerformScaling.sh [-h|--help]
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

list_from_datastore_script="${HOME}/services/datastore/config/wrapper/ListFromDatastore.sh"
shutdown_this_autoscaler_script="${HOME}/utilities/housekeeping/ShutdownThisAutoscaler.sh"
extract_config_value_script="${HOME}/utilities/config/ExtractConfigValue.sh"
get_public_ip_script="${HOME}/utilities/processing/GetPublicIP.sh"
get_server_name_script="${HOME}/services/server/GetServerName.sh"
get_server_public_ip_addresses_script="${HOME}/services/server/GetServerPublicIPAddresses.sh"
list_from_datastore_script_2="${HOME}/services/datastore/operations/ListFromDatastore.sh"
build_webserver_script="${HOME}/autoscaler/BuildWebserver.sh"

if [ ! -d ${HOME}/logs/scaling_event ]
then
	"${MKDIR}" -p ${HOME}/logs/scaling_event
fi

log_file="event_out_$(${DATE} | ${SED} 's/ //g')"
err_file="event_err_$(${DATE} | ${SED} 's/ //g')"

"${ECHO}" "Log file is at: ${HOME}/logs/scaling_event/${log_file}"
"${ECHO}" "Error file is at: ${HOME}/logs/scaling_event/${err_file}"

exec 1>>${HOME}/logs/scaling_event/${log_file}
exec 2>>${HOME}/logs/scaling_event/${err_file}

#Scaling can be switched off if you create a file SWITCH_OFF_SCALING in the config datastore
if [ "$("${list_from_datastore_script}" "config" "SWITCH_OFF_SCALING")" != "" ]
then
	exit
fi

# We need to get authorisation to scale (in other words, this script is called from cron every few minutes) and if it is called before the previous
# call has completed then we are not authorised to scale. If we are still not authorised to scale after 30 minutes then something must be wrong
# because 30 minutes is way longer than an webserver should take to build out so we remove the blcok on our scaling and reboot the autoscaler
# in case its in some weird state. The scaling will be able to happen the next time its actioned from cron post reboot
if [ -f ${HOME}/runtime/NOT_AUTHORISED_TO_SCALE ]
then
	if test "$(${FIND} ${HOME}/runtime/NOT_AUTHORISED_TO_SCALE -mmin +30)"
	then
		"${ECHO}" "${0} $(${DATE}): Scaling has been contnuously disabled for more than 30 minutes there must be something wrong and so must be rebooted" >> ${HOME}/logs/${logdir}/ScalingEventsLog.log
		"${ECHO}" "${0} $(${DATE}): Authorising post reboot scaling" >> ${HOME}/logs/${logdir}/ScalingEventsLog.log
		"${TOUCH}" ${HOME}/runtime/AUTHORISED_TO_SCALE
		"${RM}" ${HOME}/runtime/NOT_AUTHORISED_TO_SCALE
		"${shutdown_this_autoscaler_script}" "reboot"
	fi
fi

# We are certainly not intially provisioning yet and if we think we are we need to get that idea out of our head
if [ "$(${LS} ${HOME}/runtime/INITIALLY_PROVISIONING* 2>/dev/null)" != "" ]
then
	"${RM}" ${HOME}/runtime/INITIALLY_PROVISIONING*
fi

#Just make absolutely sure we are authorised to scale and if we are not, exit
if [ ! -f ${HOME}/runtime/AUTHORISED_TO_SCALE ]
then
	exit
fi

CLOUDHOST="$("${extract_config_value_script}" 'CLOUDHOST')"
BUILD_IDENTIFIER="$("${extract_config_value_script}" 'BUILDIDENTIFIER')"
REGION="$("${extract_config_value_script}" 'REGION')"
ALGORITHM="$("${extract_config_value_script}" 'ALGORITHM')"
SSH_PORT="$("${extract_config_value_script}" 'SSHPORT')"
SERVER_USER="$("${extract_config_value_script}" 'SERVERUSER')"
SERVER_USER_PASSWORD="$("${extract_config_value_script}" 'SERVERUSERPASSWORD')"
MAX_WEBSERVERS="$("${extract_config_value_script}" 'MAXWEBSERVERS')"

SUDO=" DEBIAN_FRONTEND=noninteractive ${ECHO} ${SERVER_USER_PASSWORD} | ${SUDO} -S "

#Report up what we are doing
autoscalerip="$("${get_public_ip_script}")"
"${ECHO}" "${0} $(${DATE}): This autoscaler's IP address is ${autoscalerip}" >> ${HOME}/logs/${logdir}/ScalingEventsLog.log

#Make very sure we have got the autoscaler name
autoscaler_name="$("${get_server_name_script}" ${autoscalerip})"
"${ECHO}" "${0} $(${DATE}): This autoscaler's name is ${autoscaler_name}" >> ${HOME}/logs/${logdir}/ScalingEventsLog.log

autoscaler_no="$(${ECHO} ${autoscaler_name} | ${AWK} -F'-' '{print $2}')"
initial_no_webservers="$("${get_server_public_ip_addresses_script}" "ws-${REGION}-${BUILD_IDENTIFIER}-${autoscaler_no}" | ${TR} '\n' ' ' | "${WC}" -w)"

"${ECHO}" "${0} $(${DATE}): This machine is found to be autoscaler number ${autoscaler_no}" >> ${HOME}/logs/${logdir}/ScalingEventsLog.log
"${ECHO}" "${0} $(${DATE}): I found the existing number of actioned webservers to be ${initial_no_webservers}" >> ${HOME}/logs/${logdir}/ScalingEventsLog.log

NO_WEBSERVERS="$("${list_from_datastore_script_2}" "scaling" "autoscaler-${autoscaler_no}/"  "scaling-${CLOUDHOST}-${REGION}" | ${SED} -e 's/STATIC_SCALE//g' -e 's/:/ /g' -e 's/^ //g')"

if [ "${NO_WEBSERVERS}" = "" ]
then
	exit
fi

no_needed_here="$((NO_WEBSERVERS - initial_no_webservers))"

if [ "${no_needed_here}" -lt "0" ]
then
	no_needed_here="0"
fi

#Sanity check what we have got here as our number of webservers needed
if ! [ $("${EXPR}" match "${no_needed_here}" '^\([0-9]\+\)$') ]
then
	exit
fi

if ! [ $("${EXPR}" match "${MAX_WEBSERVERS}" '^\([0-9]\+\)$') ]
then
	exit
fi

#Set a hard limit so that if something is really wrong we don't scale to some huge number
HARD_LIMIT_WEBSERVERS="20"

if [ "${MAX_WEBSERVERS}" -gt "${HARD_LIMIT_WEBSERVERS}" ]
then
	MAX_WEBSERVERS="20"
fi

if [ "${no_needed_here}" -gt "${MAX_WEBSERVERS}" ]
then
	no_needed_here="${MAX_WEBSERVERS}"
fi

"${ECHO}" "${0} `${DATE}`: I found the total number of webservers that need to be running based on the current scaling policy on this autoscaler to be: ${no_needed_here}" >> ${HOME}/logs/${logdir}/ScalingEventsLog.log
if [ "${no_needed_here}" -gt "0" ]
then
	loop="0"

	# So we have lift off meaning that we are about to start scaling and what that means is that we need to make a note that we are not authorised
	# to scale whilst scaling
	"${RM}" ${HOME}/runtime/AUTHORISED_TO_SCALE
	"${TOUCH}" ${HOME}/runtime/NOT_AUTHORISED_TO_SCALE

	"${ECHO}" "${0} `${DATE}`: A scaling cycle has been initiated, additional new scaling events will not be processed until this scaling cycle is complete" >> ${HOME}/logs/${logdir}/ScalingEventsLog.log

	#We build a machine monitoring it to see if it takes longer than 30 minutes to build. 30 mins is way to long for a machine to take to buid
	#and so if it takes 30 minutes we know something is wrong and we need to clean up
	#We concurrently build all the webservers that we calcuated we need for this build cycle this makes it snappy
	while [ "${loop}" -le "`${EXPR} ${no_needed_here} - 1`" ]
	do
		loop="`${EXPR} ${loop} + 1`"
		"${TOUCH}" ${HOME}/runtime/AUTOSCALINGMONITOR:${loop}
		"${build_webserver_script}" ${loop} &
		"${SLEEP}" 10
	done

	"${ECHO}" "${0} `${DATE}`: This autoscaler is now waiting for the new webservers to build and will continue after they have all completed" >> ${HOME}/logs/${logdir}/ScalingEventsLog.log
	"${ECHO}" "${0} `${DATE}`: Action will be taken if any webserver that we are building doesn't complete in a maximum time of 30 minutes" >> ${HOME}/logs/${logdir}/ScalingEventsLog.log

	#Keep monioring until the monitor is removed by the build process which means that we consider it a pukka build
	while [ "$(${LS} ${HOME}/runtime/AUTOSCALINGMONITOR* 2>/dev/null)" != "" ]
	do
		loop1="1"
		while [ "${loop1}" -le "${no_needed_here}" ]
		do
			if [ -f ${HOME}/runtime/AUTOSCALINGMONITOR:${loop1} ]
			then
				#If it takes longer than 30 minutes remove the monitor and elsewhere this will be considered a "stalled build" and treated accordingly
				if test "$(${FIND} ${HOME}/runtime/AUTOSCALINGMONITOR:${loop1} -mmin +30 2>/dev/null)"
				then
					"${ECHO}" "${0} $(${DATE}): Have removed autoscaling monitor ${loop1} because it was older than 30 minutes which looks like a stall" >> ${HOME}/logs/${logdir}/ScalingEventsLog.log
					"${RM}" ${HOME}/runtime/AUTOSCALINGMONITOR:${loop1}
				fi
			fi
			"${SLEEP}" 10
			loop1="$((loop1 + 1))"
		done
	done

	#If we are here then it means that all monitors have been removed which means that we can authorised the next call coming in from cron
	#To this script to scale if it needs to

	"${TOUCH}" ${HOME}/runtime/AUTHORISED_TO_SCALE
	"${RM}" ${HOME}/runtime/NOT_AUTHORISED_TO_SCALE

	"${ECHO}" "${0} $(${DATE}): This autoscaler has now been re-authorised to scale in response to new scaling events" >> ${HOME}/logs/${logdir}/ScalingEventsLog.log

	"${ECHO}" "${0} $(${DATE}): Rebooting autoscaler before next scaling event for hygiene reasons" >> ${HOME}/logs/${logdir}/ScalingEventsLog.log
	"${shutdown_this_autoscaler_script}" "reboot"
fi
