#!/bin/sh
#: Name:        ProvisionServer.sh
#: Purpose:     Prepares cloud-init user-data, image/snapshot ID, and native firewall ID, then triggers instance provisioning.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       ProvisionServer.sh <server_size> <server_name>
#:              ProvisionServer.sh [-h|--help]
#:              Parameters:
#:              $1         [Required] Cloud provider hardware size plan / tier slug
#:              $2         [Required] Unique hostname / label assigned to the provisioned server
#:              Environment:
#:              HOME       Resolved automatically from /home/homedir.dat and exported
#:              Dependencies:
#:              - /home/homedir.dat
#:              - ${HOME}/utilities/config/ExtractConfigValue.sh
#:              - ${HOME}/services/server/GetOperatingSystemVersion.sh
#:              - ${HOME}/autoscaler/InitialiseCloudInit.sh
#:              - ${HOME}/services/security/firewall/ConfigureNativeFirewall.sh
#:              - ${HOME}/services/server/<cloudhost>/ProvisionServer.sh
#:              - External binaries: cat, echo, grep, cut, sed, awk, cp, chmod
#:              Exit Codes:
#:              0          Cloud instance provisioned cleanly by provider driver
#:              1          Missing /home/homedir.dat, invalid arguments, missing config/cloud-init, or provider failure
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
get_operating_system_version_script="${HOME}/services/server/GetOperatingSystemVersion.sh"
initialise_cloud_init_script="${HOME}/autoscaler/InitialiseCloudInit.sh"
configure_native_firewall_script="${HOME}/services/security/firewall/ConfigureNativeFirewall.sh"

if [ -z "${HOME}" ] || [ ! -d "${HOME}" ]
then
	"${ECHO}" "Error: Resolved HOME directory '${HOME}' is invalid." >&2
	exit 1
fi

if [ -z "${1}" ] || [ -z "${2}" ]
then
	"${ECHO}" "Error: 2 server arguments are required." >&2
	"${ECHO}" "Usage: ${0} <server_size> <server_name>" >&2
	exit 1
fi

server_size="${1}"
server_name="${2}"

os_version_script="${get_operating_system_version_script}"
cloud_init_script="${initialise_cloud_init_script}"

if [ ! -x "${extract_script}" ] || [ ! -x "${os_version_script}" ] || [ ! -x "${cloud_init_script}" ]
then
	"${ECHO}" "Error: Required helper scripts missing or not executable under ${HOME}." >&2
	exit 1
fi

set +e
CLOUDHOST="$("${extract_config_value_script}" 'CLOUDHOST')"
REGION="$("${extract_config_value_script}" 'REGION')"
ACTIVE_FIREWALLS="$("${extract_config_value_script}" 'ACTIVEFIREWALLS')"
BUILD_FROM_SNAPSHOT="$("${extract_config_value_script}" 'BUILDFROMSNAPSHOT')"
OS_CHOICE="$("${os_version_script}" 2>/dev/null | ${SED} "s/'//g")"
set -e

if [ -z "${CLOUDHOST}" ] || [ -z "${REGION}" ]
then
	"${ECHO}" "Error: Required configuration values (CLOUDHOST or REGION) are missing." >&2
	exit 1
fi

provision_server_script="${HOME}/services/server/${CLOUDHOST}/ProvisionServer.sh"


"${cloud_init_script}"

yaml_template="${HOME}/runtime/cloud-init/webserver.yaml"
if [ ! -r "${yaml_template}" ]
then
	"${ECHO}" "Error: Cloud config file not found at ${yaml_template}" >&2
	exit 1
fi

user_data_path="${HOME}/runtime/cloud-init/webserver-${server_name}.yaml"
(
umask 077
"${CP}" "${yaml_template}" "${user_data_path}"
"${CHMOD}" 600 "${user_data_path}"
)
"${SED}" -i "s|XXXXWEBSERVER_HOSTNAMEXXXX|${server_name}|g" "${user_data_path}"

snapshot_id=""
if [ "${BUILD_FROM_SNAPSHOT}" = "1" ]
then
	set +e
	snapshot_id="$("${extract_script}" 'SNAPSHOTID')"
	set -e
fi

image="${OS_CHOICE}"
if [ "${BUILD_FROM_SNAPSHOT}" = "1" ] && [ -n "${snapshot_id}" ]
then
	image="${snapshot_id}"
fi

if [ -z "${image}" ]
then
	"${ECHO}" "Error: Unable to resolve OS image or snapshot ID for provisioning." >&2
	exit 1
fi

firewall_id=""
if [ "${ACTIVE_FIREWALLS}" = "2" ] || [ "${ACTIVE_FIREWALLS}" = "3" ]
then
	native_fw_script="${configure_native_firewall_script}"
	if [ -x "${native_fw_script}" ]
	then
		set +e
		firewall_id="$("${native_fw_script}" "adt-webserver" 2>/dev/null | ${GREP} 'ADT_FIREWALL_ID:' | "${AWK}" -F':' '{print $NF}')"
		set -e
	fi
fi

if [ -z "${firewall_id}" ]
then
	firewall_id="-1"
fi

script_path="${provision_server_script}"

if [ ! -f "${script_path}" ]
then
	"${ECHO}" "Error: Script not found at ${script_path}" >&2
	exit 1
fi

if [ ! -x "${script_path}" ]
then
	"${ECHO}" "Error: Script at ${script_path} is not executable." >&2
	exit 1
fi

exec "${script_path}" "${REGION}" "${image}" "${server_size}" "${server_name}" "${user_data_path}" "${firewall_id}" "${snapshot_id}"
