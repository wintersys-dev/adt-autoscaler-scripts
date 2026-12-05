#!/bin/sh
#: Name:        InitialiseCloudInit.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (InitialiseCloudInit.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       InitialiseCloudInit.sh [options]
#:              InitialiseCloudInit.sh [-h|--help]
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
git_provider_domain_script="${HOME}/services/git/GitProviderDomain.sh"
send_email_script="${HOME}/services/email/SendEmail.sh"

if [ ! -d ${HOME}/logs/initialise_cloudinit ]
then
	"${MKDIR}" -p ${HOME}/logs/initialise_cloudinit
fi

log_file="cloudinit_out_$(${DATE} | ${SED} 's/ //g')"
err_file="cloudinit_err_$(${DATE} | ${SED} 's/ //g')"

"${ECHO}" "Log file is at: ${HOME}/logs/initialise_cloudinit/${log_file}"
"${ECHO}" "Error file is at: ${HOME}/logs/einitialise_cloudinit/${err_file}"

exec 1>>${HOME}/logs/initialise_cloudinit/${log_file}
exec 2>>${HOME}/logs/initialise_cloudinit/${err_file}

CLOUDHOST="$("${extract_config_value_script}" 'CLOUDHOST')"
SERVER_USER="$("${extract_config_value_script}" 'SERVERUSER')"
SERVER_USER_PASSWORD="$("${extract_config_value_script}" 'SERVERUSERPASSWORD')"
SERVER_USER_PASSWORD_HASHED="$(${MKPASSWD} -m sha512crypt ${SERVER_USER_PASSWORD})"
ALGORITHM="$("${extract_config_value_script}" 'ALGORITHM')"
BUILD_IDENTIFIER="$("${extract_config_value_script}" 'BUILDIDENTIFIER')"
INFRASTRUCTURE_REPOSITORY_OWNER="$("${extract_config_value_script}" 'INFRASTRUCTUREREPOSITORYOWNER')"
INFRASTRUCTURE_REPOSITORY_PROVIDER="$("${extract_config_value_script}" 'INFRASTRUCTUREREPOSITORYPROVIDER')"
SSH_PUBLIC_KEY="$(${CAT} ${HOME}/.ssh/id_${ALGORITHM}_AGILE_DEPLOYMENT_BUILD_KEY_${BUILD_IDENTIFIER}.pub)"
SSH_PRIVATE_KEY_TRIMMED="$(${CAT} ${HOME}/.ssh/id_${ALGORITHM}_AGILE_DEPLOYMENT_BUILD_KEY_${BUILD_IDENTIFIER} | ${GREP} -v '^----' | "${TR}" -d '\n')"
webserver_configuration_settings="$(${CAT} ${HOME}/runtime/webserver_configuration_settings.dat | ${GZIP} -f | ${BASE64} | ${TR} -d '\n')"
build_styles_settings="$(${CAT} ${HOME}/runtime/software.dat  | ${GREP} -v "^#" | ${GZIP} -f | ${BASE64} | ${TR} -d '\n')"
firewall_port_settings="$(${CAT} ${HOME}/runtime/firewall.dat | ${GREP} -v "^#" | ${GZIP} -f | ${BASE64} | ${TR} -d '\n')"
application_settings="$(${CAT} ${HOME}/runtime/application.dat  | ${GREP} -v "^#" | ${GZIP} -f | ${BASE64} | ${TR} -d '\n')"
TIMEZONE_CONTINENT="$("${extract_config_value_script}" SERVERTIMEZONECONTINENT)"
TIMEZONE_CITY="$("${extract_config_value_script}"  SERVERTIMEZONECITY)"
BUILD_FROM_SNAPSHOT="$("${extract_config_value_script}"  BUILDFROMSNAPSHOT)"
TIMEZONE="${TIMEZONE_CONTINENT}/${TIMEZONE_CITY}"
SSH_PORT="$("${extract_config_value_script}"  SSHPORT)"

if [ ! -d ${HOME}/runtime/cloud-init ]
then
	"${MKDIR}" -p ${HOME}/runtime/cloud-init
fi

#Transfer the default cloud-init script to our working area so it can be filled with live data
if [ "${BUILD_FROM_SNAPSHOT}" = "1" ]
then
	"${CP}" ${HOME}/services/server/cloud-init/${CLOUDHOST}/webserver-by-snapshot.yaml ${HOME}/runtime/cloud-init/webserver.yaml
else
	"${CP}" ${HOME}/services/server/cloud-init/${CLOUDHOST}/webserver.yaml ${HOME}/runtime/cloud-init/webserver.yaml
fi

if [ -f ${HOME}/runtime/DBaaS_CERT  ]
then
	"${SED}" -i 's/#DBAAS_CERT//g' ${HOME}/runtime/cloud-init/webserver.yaml
	dbaas_cert="$(${CAT} ${HOME}/runtime/DBaaS_CERT  | ${GZIP} -f | ${BASE64} | ${TR} -d '\n')"
else
	"${SED}" -i '/#DBAAS_CERT/d' ${HOME}/runtime/cloud-init/webserver.yaml
fi

git_provider_domain="$("${git_provider_domain_script}" ${INFRASTRUCTURE_REPOSITORY_PROVIDER})"

# Replace placholder tokens with live data that is needed for this build
"${SED}" -i "s;XXXXSSH_PORTXXXX;${SSH_PORT};g" ${HOME}/runtime/cloud-init/webserver.yaml
"${SED}" -i "s;XXXXTIMEZONEXXXX;${TIMEZONE};g" ${HOME}/runtime/cloud-init/webserver.yaml
"${SED}" -i "s/XXXXALGORITHMXXXX/${ALGORITHM}/g" ${HOME}/runtime/cloud-init/webserver.yaml
"${SED}" -i "s/XXXXSERVER_USERXXXX/${SERVER_USER}/g" ${HOME}/runtime/cloud-init/webserver.yaml
"${SED}" -i "s;XXXXSERVER_USER_PASSWORDXXXX;${SERVER_USER_PASSWORD_HASHED};g" ${HOME}/runtime/cloud-init/webserver.yaml
"${SED}" -i "s;XXXXDBAAS_CERTXXXX;${dbaas_cert};g" ${HOME}/runtime/cloud-init/webserver.yaml
"${SED}" -i "s/XXXXBUILD_IDENTIFIERXXXX/${BUILD_IDENTIFIER}/g" ${HOME}/runtime/cloud-init/webserver.yaml
"${SED}" -i "s/XXXXINFRASTRUCTURE_REPOSITORY_OWNERXXXX/${INFRASTRUCTURE_REPOSITORY_OWNER}/g" ${HOME}/runtime/cloud-init/webserver.yaml
"${SED}" -i "s;XXXXSSH_PUBLIC_KEYXXXX;${SSH_PUBLIC_KEY};g" ${HOME}/runtime/cloud-init/webserver.yaml
"${SED}" -i "s;XXXXSSH_PRIVATE_KEYXXXX;${SSH_PRIVATE_KEY_TRIMMED};g" ${HOME}/runtime/cloud-init/webserver.yaml
"${SED}" -i "s;XXXXWEBSERVER_CONFIGURATIONXXXX;${webserver_configuration_settings};g" ${HOME}/runtime/cloud-init/webserver.yaml
"${SED}" -i "s;XXXXBUILDSTYLES_SETTINGSXXXX;${build_styles_settings};g" ${HOME}/runtime/cloud-init/webserver.yaml
"${SED}" -i "s;XXXXFIREWALL_PORT_SETTINGSXXXX;${firewall_port_settings};g" ${HOME}/runtime/cloud-init/webserver.yaml
"${SED}" -i "s/XXXXGIT_PROVIDER_DOMAINXXXX/${git_provider_domain}/g" ${HOME}/runtime/cloud-init/webserver.yaml
"${SED}" -i "s;XXXXAPPLICATION_SETTINGSXXXX;${application_settings};g" ${HOME}/runtime/cloud-init/webserver.yaml

#Activate the correct webserver by removing the block on it
WEBSERVER_CHOICE="$("${extract_config_value_script}" 'WEBSERVERCHOICE')"
if [ "${WEBSERVER_CHOICE}" = "NGINX" ]
then
	if [ "$(${GREP} ^NGINX:cloud-init ${HOME}/runtime/software.dat)" != "" ]
	then
		"${SED}" -i "s/#XXXXNGINXXXXX//g" ${HOME}/runtime/cloud-init/webserver.yaml
	fi
fi

if [ "${WEBSERVER_CHOICE}" = "APACHE" ]
then
	if [ "$(${GREP} ^APACHE:cloud-init ${HOME}/runtime/software.dat)" != "" ]
	then
		"${SED}" -i "s/#XXXXAPACHEXXXX//g" ${HOME}/runtime/cloud-init/webserver.yaml
	fi
fi

if [ "${WEBSERVER_CHOICE}" = "LIGHTTPD" ]
then
	if [ "$(${GREP} ^LIGHTTPD:cloud-init ${HOME}/runtime/software.dat)" != "" ]
	then
		"${SED}" -i "s/#XXXXLIGHTTPDXXXX//g" ${HOME}/runtime/cloud-init/webserver.yaml
	fi
fi

#Activate the relevant database client by removing the block on it
DATABASE_INSTALLATION_TYPE="$("${extract_config_value_script}" 'DATABASEINSTALLATIONTYPE')"
DATABASE_DBaaS_INSTALLATION_TYPE="$("${extract_config_value_script}" 'DATABASEDBaaSINSTALLATIONTYPE')"
if [ "${DATABASE_INSTALLATION_TYPE}" = "Maria" ]
then
	if [ "$(${GREP} ^MARIADB:cloud-init ${HOME}/runtime/software.dat)" != "" ]
	then
		"${SED}" -i 's/#XXXXMARIADB_CLIENTXXXX//g' ${HOME}/runtime/cloud-init/webserver.yaml
	fi
fi

if [ "$(${ECHO} ${DATABASE_DBaaS_INSTALLATION_TYPE} | ${GREP} 'MySQL')" != "" ]
then
	if [ "$(${GREP} ^MARIADB:cloud-init ${HOME}/runtime/software.dat)" != "" ]
	then
		"${SED}" -i 's/#XXXXMARIADB_CLIENTXXXX//g' ${HOME}/runtime/cloud-init/webserver.yaml
	else
		"${SED}" -i 's/#XXXXMYSQL_CLIENTXXXX//g' ${HOME}/runtime/cloud-init/webserver.yaml
	fi
fi

if [ "${DATABASE_INSTALLATION_TYPE}" = "Postgres" ]
then
	if [ "$(${GREP} ^POSTGRES:cloud-init ${HOME}/runtime/software.dat)" != "" ]
	then
		"${SED}" -i 's/#XXXXPOSTRGESQL_CLIENTXXXX//g' ${HOME}/runtime/cloud-init/webserver.yaml
	fi
fi

if [ "$(${ECHO} ${DATABASE_DBaaS_INSTALLATION_TYPE} | ${GREP} 'Postgres')" != "" ]
then
	if [ "$(${GREP} ^POSTGRES:cloud-init ${HOME}/runtime/software.dat)" != "" ]
	then
		"${SED}" -i 's/#XXXXPOSTGRES_CLIENTXXXX//g' ${HOME}/runtime/cloud-init/webserver.yaml
	fi
fi

#Activate the application language by removing the block on it being installed
APPLICATION_LANGUAGE="$("${extract_config_value_script}" 'APPLICATIONLANGUAGE')"
PHP_VERSION="$("${extract_config_value_script}" 'PHPVERSION')"
BUILDOS="$("${extract_config_value_script}" 'BUILDOS')"

if [ "${APPLICATION_LANGUAGE}" = "PHP" ]
then
	"${SED}"  -i 's/#XXXXPHPXXXX//g' ${HOME}/runtime/cloud-init/webserver.yaml
	"${SED}"  -i "s/XXXXPHP_VERSIONXXXX/${PHP_VERSION}/g" ${HOME}/runtime/cloud-init/webserver.yaml

	PHP_VERSION="$("${extract_config_value_script}" 'PHPVERSION')"
	php_modules="$(${GREP} ^PHP ${HOME}/runtime/software.dat | ${SED} 's/^PHP:cloud-init://g' | "${AWK}" -F'|' '{print $1}' | "${SED}" 's/:/ /g')"
	php_module_list=""
	for php_module in ${php_modules}
	do
		php_modules_list="${php_modules_list} php${PHP_VERSION}-${php_module}"
	done

	"${SED}" -i "s/XXXXPHP_MODULESXXXX/${php_modules_list}/" ${HOME}/runtime/cloud-init/webserver.yaml

	if [ "${BUILDOS}" = "ubuntu" ]
	then
		"${SED}" -i "s/#XXXXPHPUBUNTUXXXX//" ${HOME}/runtime/cloud-init/webserver.yaml
	fi
	if [ "${BUILDOS}" = "debian" ]
	then
		"${SED}" -i "s/#XXXXPHPDEBIANXXXX//" ${HOME}/runtime/cloud-init/webserver.yaml
	fi
fi

webserver_cloud_init_status="$(${CLOUD_INIT} schema --config-file ${HOME}/runtime/cloud-init/webserver.yaml)"
"${ECHO}" "${webserver_cloud_init_status}"
if [ "$(${ECHO} ${webserver_cloud_init_status} | ${GREP} 'Invalid')" != "" ]
then
	"${ECHO}" "Invalid webserver cloud-init configuration found."
	"${send_email_script}" "INVALID CLOUD-INIT CONFIG" "Invalid webserver cloud-init configuration found." "ERROR"
fi
