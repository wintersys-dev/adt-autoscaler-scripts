#!/bin/sh
#: Name:        PerformScaling.sh
#: Purpose:     Create Webservers up to the defined number of webservers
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

list_from_datastore_script="${HOME}/services/datastore/config/wrapper/ListFromDatastore.sh"
shutdown_this_autoscaler_script="${HOME}/utilities/housekeeping/ShutdownThisAutoscaler.sh"
extract_config_value_script="${HOME}/utilities/config/ExtractConfigValue.sh"
get_public_ip_script="${HOME}/utilities/processing/GetPublicIP.sh"
get_server_name_script="${HOME}/services/server/GetServerName.sh"
get_server_public_ip_addresses_script="${HOME}/services/server/GetServerPublicIPAddresses.sh"
list_from_datastore_script_2="${HOME}/services/datastore/operations/ListFromDatastore.sh"
build_webserver_script="${HOME}/autoscaler/BuildWebserver.sh"

scaling_log="${HOME}/logs/${logdir}/ScalingEventsLog.log"

if [ ! -d "${HOME}/logs/scaling_event" ]
then
	"${MKDIR}" -p "${HOME}/logs/scaling_event"
fi

log_file="event_out_$("$DATE" | "$SED" 's/ //g')"
err_file="event_err_$("$DATE" | "$SED" 's/ //g')"

"${ECHO}" "Log file is at: ${HOME}/logs/scaling_event/${log_file}"
"${ECHO}" "Error file is at: ${HOME}/logs/scaling_event/${err_file}"

exec 1>>"${HOME}/logs/scaling_event/${log_file}"
exec 2>>"${HOME}/logs/scaling_event/${err_file}"

if [ -n "$("$list_from_datastore_script" config SWITCH_OFF_SCALING)" ]
then
	exit 0
fi

if [ -f "${HOME}/runtime/NOT_AUTHORISED_TO_SCALE" ]
then
	if [ -n "$("$FIND" "${HOME}/runtime/NOT_AUTHORISED_TO_SCALE" -mmin +30)" ]
	then
		"${ECHO}" "${0} $("$DATE"): Scaling disabled >30 mins; rebooting" \
			>> "${scaling_log}"
		"${ECHO}" "${0} $("$DATE"): Authorising post reboot scaling" \
			>> "${scaling_log}"
		"${TOUCH}" "${HOME}/runtime/AUTHORISED_TO_SCALE"
		"${RM}" "${HOME}/runtime/NOT_AUTHORISED_TO_SCALE"
		"${shutdown_this_autoscaler_script}" "reboot"
	fi
fi

if [ -n "$("$LS" "${HOME}/runtime/INITIALLY_PROVISIONING"* 2>/dev/null)" ]
then
	"${RM}" "${HOME}/runtime/INITIALLY_PROVISIONING"*
fi

if [ ! -f "${HOME}/runtime/AUTHORISED_TO_SCALE" ]
then
	exit 0
fi
CLOUDHOST=$("$extract_config_value_script" CLOUDHOST)
BUILD_IDENTIFIER=$("$extract_config_value_script" BUILDIDENTIFIER)
REGION=$("$extract_config_value_script" REGION)
MAX_WEBSERVERS=$("$extract_config_value_script" MAXWEBSERVERS)

autoscalerip=$("$get_public_ip_script")
"${ECHO}" "${0} $("$DATE"): Autoscaler IP is ${autoscalerip}" \
	>> "${scaling_log}"

autoscaler_name=$("$get_server_name_script" "${autoscalerip}")
"${ECHO}" "${0} $("$DATE"): Autoscaler name is ${autoscaler_name}" \
	>> "${scaling_log}"

autoscaler_no=$("${PRINTF}" '%s\n' "${autoscaler_name}" | "$AWK" -F'-' '{print $2}')
ws_prefix="ws-${REGION}-${BUILD_IDENTIFIER}-${autoscaler_no}"
initial_no_webservers=$("$get_server_public_ip_addresses_script" "${ws_prefix}" | "$WC" -w)

"${ECHO}" "${0} $("$DATE"): Autoscaler number ${autoscaler_no}" \
	>> "${scaling_log}"
"${ECHO}" "${0} $("$DATE"): Existing webservers: ${initial_no_webservers}" \
	>> "${scaling_log}"

NO_WEBSERVERS=$("$list_from_datastore_script_2" scaling "autoscaler-${autoscaler_no}/" "scaling-${CLOUDHOST}-${REGION}" | "$SED" -e 's/STATIC_SCALE//g' -e 's/:/ /g' -e 's/^ //g')

if [ -z "${NO_WEBSERVERS}" ]
then
	exit 0
fi

no_needed_here=$((NO_WEBSERVERS - initial_no_webservers))

if [ "${no_needed_here}" -lt 0 ]
then
	no_needed_here="0"
fi

# Portable POSIX integer checks (replaces non-POSIX expr match)
case "${no_needed_here}" in
	''|*[!0-9]*) exit 0 ;;
esac

case "${MAX_WEBSERVERS}" in
	''|*[!0-9]*) exit 0 ;;
esac

HARD_LIMIT_WEBSERVERS="20"

if [ "${MAX_WEBSERVERS}" -gt "${HARD_LIMIT_WEBSERVERS}" ]
then
	MAX_WEBSERVERS="${HARD_LIMIT_WEBSERVERS}"
fi

if [ "${no_needed_here}" -gt "${MAX_WEBSERVERS}" ]
then
	no_needed_here="${MAX_WEBSERVERS}"
fi
"${ECHO}" "${0} $("$DATE"): Total webservers needed: ${no_needed_here}" \
	>> "${scaling_log}"

if [ "${no_needed_here}" -gt 0 ]
then
	loop="0"

	"${RM}" "${HOME}/runtime/AUTHORISED_TO_SCALE"
	"${TOUCH}" "${HOME}/runtime/NOT_AUTHORISED_TO_SCALE"

	"${ECHO}" "${0} $("$DATE"): Scaling cycle initiated; locking new events" \
		>> "${scaling_log}"

	while [ "${loop}" -le $((no_needed_here - 1)) ]
	do
		loop=$((loop + 1))
		"${TOUCH}" "${HOME}/runtime/AUTOSCALINGMONITOR:${loop}"
		"${build_webserver_script}" "${loop}" &
		"${SLEEP}" 10
	done

	"${ECHO}" "${0} $("$DATE"): Waiting for new webservers to build (30m max)" \
		>> "${scaling_log}"

	while [ -n "$("$LS" "${HOME}/runtime/AUTOSCALINGMONITOR"* 2>/dev/null)" ]
	do
		loop1="1"
		while [ "${loop1}" -le "${no_needed_here}" ]
		do
			mon_file="${HOME}/runtime/AUTOSCALINGMONITOR:${loop1}"
			if [ -f "${mon_file}" ]
			then
				if [ -n "$("$FIND" "${mon_file}" -mmin +30 2>/dev/null)" ]
				then
					"${ECHO}" "${0} $("$DATE"): Removed stalled monitor ${loop1}" \
						>> "${scaling_log}"
					"${RM}" "${mon_file}"
				fi
			fi
			"${SLEEP}" 10
			loop1=$((loop1 + 1))
		done
	done

	"${TOUCH}" "${HOME}/runtime/AUTHORISED_TO_SCALE"
	"${RM}" "${HOME}/runtime/NOT_AUTHORISED_TO_SCALE"

	"${ECHO}" "${0} $("$DATE"): Autoscaler re-authorised for scaling events" \
		>> "${scaling_log}"
	"${ECHO}" "${0} $("$DATE"): Rebooting autoscaler for hygiene" \
		>> "${scaling_log}"
	"${shutdown_this_autoscaler_script}" "reboot"
fi

