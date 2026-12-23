#! /bin/bash
set -Eeuo pipefail
trap 'log "ERROR" "Command failed at line $LINENO (exit $?)"' ERR

LOGFILE="/var/log/boundary-cloud-init.log"
SYSTEMD_DIR="/etc/systemd/system"
BOUNDARY_DIR_CONFIG="/etc/boundary.d"
BOUNDARY_CONFIG_PATH="$BOUNDARY_DIR_CONFIG/worker.hcl"
BOUNDARY_DIR_LICENSE="/opt/boundary/license"
BOUNDARY_DIR_LOGS="/var/log/boundary"
BOUNDARY_DIR_BSR="/opt/boundary/bsr"
BOUNDARY_DIR_BIN="/usr/bin"
BOUNDARY_USER="boundary"
BOUNDARY_GROUP="boundary"
PRODUCT="boundary"
BOUNDARY_VERSION="${boundary_version}"
VERSION=$BOUNDARY_VERSION
REQUIRED_PACKAGES="unzip jq curl openssl"
ADDITIONAL_PACKAGES="${additional_package_names}"
IAM_TOKEN_REQUEST="/etc/boundary-iam-token-request"
SM_URL="https://${sm_instance_guid}.private.${sm_region}.secrets-manager.appdomain.cloud"

function log {
  local level="$1"
  local message="$2"
  local timestamp=$(date +"%Y-%m-%d %H:%M:%S")
  local log_entry="$timestamp [$level] - $message"

  echo "$log_entry" | tee -a "$LOGFILE"
}

function exit_script {
  if [[ "$1" == 0 ]]; then
    log "INFO" "Boundary custom_data script finished successfully!"
  else
    log "ERROR" "Boundary custom_data script finished with error code $1."
  fi

  exit "$1"
}

function detect_architecture {
  local ARCHITECTURE=""
  local OS_ARCH_DETECTED=$(uname -m)

  case "$OS_ARCH_DETECTED" in
    "x86_64"*)
      ARCHITECTURE="linux_amd64"
      ;;
    *)
      # The IBM Cloud Logs agent is published for amd64 only.
      log "ERROR" "Unsupported architecture detected: '$OS_ARCH_DETECTED'. "
      exit_script 1
      ;;
  esac

  echo "$ARCHITECTURE"
}

function detect_os_distro {
  local OS_DISTRO_NAME=$(grep "^NAME=" /etc/os-release | cut -d"\"" -f2)
  local OS_DISTRO_DETECTED

  case "$OS_DISTRO_NAME" in
    "Ubuntu"*)
      OS_DISTRO_DETECTED="ubuntu"
      ;;
    "Red Hat"*)
      OS_DISTRO_DETECTED="rhel"
      ;;
    *)
      log "ERROR" "'$OS_DISTRO_NAME' is not a supported Linux OS distro for Boundary."
      exit_script 1
  esac

  echo "$OS_DISTRO_DETECTED"
}

# configure_sshd refuses password logins, whatever the image's own setting. The first value sshd reads wins,
# so the file sorts before the image's and cloud-init's drop-ins.
function configure_sshd() {
  cat > /etc/ssh/sshd_config.d/00-key-only.conf <<EOF
PasswordAuthentication no
KbdInteractiveAuthentication no
PermitRootLogin prohibit-password
EOF
  chmod 0600 /etc/ssh/sshd_config.d/00-key-only.conf
  sshd -t
  systemctl reload-or-restart ssh 2>/dev/null || systemctl reload-or-restart sshd
}

function install_packages() {
  local os_distro="$1"

  if [[ "$os_distro" == "ubuntu" ]]; then
    export DEBIAN_FRONTEND=noninteractive
    apt-get update -y
    apt-get install -y $REQUIRED_PACKAGES gnupg $ADDITIONAL_PACKAGES
  elif [[ "$os_distro" == "rhel" ]]; then
    dnf install -y $REQUIRED_PACKAGES gnupg2 $ADDITIONAL_PACKAGES
  else
    log "ERROR" "Unable to determine package manager"
  fi
}

function get_iam_token {
  (
    umask 077
    cat > "$IAM_TOKEN_REQUEST" <<EOF
header = "Content-Type: application/x-www-form-urlencoded"
data-urlencode = "grant_type=urn:ibm:params:oauth:grant-type:apikey"
data-urlencode = "apikey=${node_api_key}"
EOF
  )
  curl -sS --fail -X POST "https://iam.cloud.ibm.com/identity/token" --config "$IAM_TOKEN_REQUEST" | jq -r .access_token
}

# install_logs_agent installs the IBM Cloud Logs agent and sends this script's log and the files Boundary
# writes its events to. Files only: the agent's journal input is not supported by IBM and stops the agent on
# RHEL 10. It runs before Boundary is installed and configured, so that a failed start is visible outside the node.
function install_logs_agent() {
  local os_distro="$1"
  local bucket="https://logs-router-agent-install-packages.s3.us.cloud-object-storage.appdomain.cloud"
  local package work_dir

  if [[ "$os_distro" == "ubuntu" ]]; then
    package="logs-router-agent-ubuntu$(. /etc/os-release && echo "$VERSION_ID" | cut -d. -f1)-${cloud_logs_agent_version}.deb"
  else
    # IBM publishes no package for RHEL 10; the RHEL 9 package is used.
    package="logs-router-agent-${cloud_logs_agent_version}.rpm"
  fi

  work_dir=$(mktemp -d)
  curl -sSL --fail --output-dir "$work_dir" -O "$bucket/$package" -O "$bucket/$package.sha256"
  (cd "$work_dir" && sha256sum -c "$package.sha256")
  if [[ "$os_distro" == "ubuntu" ]]; then
    apt-get install -y "$work_dir/$package"
  else
    # IBM does not sign the package, and dnf on RHEL 9 refuses an unsigned one. Its checksum was verified above.
    rpm -i "$work_dir/$package"
  fi
  rm -rf "$work_dir"

  # The agent's health endpoint listens on every address by default.
  sed -i 's/^\(  HTTP_Listen  *\).*/\1127.0.0.1/' /etc/fluent-bit/fluent-bit.conf

  cat > /etc/fluent-bit/inputs.conf <<EOF
[INPUT]
  Name              tail
  Tag               host.*
  Path              $LOGFILE,$BOUNDARY_DIR_LOGS/*.log
  Path_Key          file
  DB                /var/lib/fluent-bit/fluent-bit.DB
  Buffer_Chunk_Size 32KB
  Buffer_Max_Size   256KB
  Skip_Long_Lines   On
  Refresh_Interval  10
  Read_from_Head    On
  storage.type      filesystem
  storage.pause_on_chunks_overlimit on
EOF

  cat > /etc/fluent-bit/outputs.conf <<EOF
[OUTPUT]
  Name                logger-icl-output-plugin
  Id                  icl-output-plugin
  Match               *
  Retry_Limit         False
  Target_Host         ${cloud_logs_ingress_host}
  Target_Port         3443
  Target_Path         /logs/v1/singles
  Authentication_Mode IAMAPIKey
  IAM_Environment     PrivateProduction
  Logging_Level       info
EOF

  # The agent takes its API key from the environment. It is the node's key, copied from the token request.
  (
    umask 077
    {
      echo "APPLICATION_NAME=${friendly_name_prefix}-boundary"
      echo "SUBSYSTEM_NAME=$(hostname -s)"
      sed -n 's/^data-urlencode = "apikey=\(.*\)"$/IAM_API_KEY=\1/p' "$IAM_TOKEN_REQUEST"
    } > /etc/fluent-bit/env.conf
  )

  systemctl daemon-reload
  systemctl enable fluent-bit
  systemctl restart fluent-bit
}

# The token request holds the node's API key; nothing needs it after the secret is read.
function remove_iam_token_request {
  rm -f "$IAM_TOKEN_REQUEST"
}

function user_group_create {
  sudo groupadd --system $BOUNDARY_GROUP
  sudo useradd --system -m -d $BOUNDARY_DIR_CONFIG -g $BOUNDARY_GROUP $BOUNDARY_USER
}

function directory_create {
  directories=( $BOUNDARY_DIR_CONFIG $BOUNDARY_DIR_LICENSE $BOUNDARY_DIR_LOGS%{ if enable_session_recording } $BOUNDARY_DIR_BSR%{ endif } )

  for directory in "$${directories[@]}"; do
    mkdir -p $directory
    sudo chown $BOUNDARY_USER:$BOUNDARY_GROUP $directory
    sudo chmod 750 $directory
  done
}

function checksum_verify {
  local os_arch="$1"

  # https://www.hashicorp.com/en/trust/security
  log "INFO" "Verifying the integrity of the $${PRODUCT} binary."
  export GNUPGHOME=./.gnupg
  log "INFO" "Importing HashiCorp GPG key."
  sudo curl -s https://www.hashicorp.com/.well-known/pgp-key.txt | gpg --import

  log "INFO" "Downloading $${PRODUCT} binary"
  sudo curl -Os https://releases.hashicorp.com/"$${PRODUCT}"/"$${VERSION}"/"$${PRODUCT}"_"$${VERSION}"_"$${os_arch}".zip
  log "INFO" "Downloading Boundary Enterprise binary checksum files"
  sudo curl -Os https://releases.hashicorp.com/"$${PRODUCT}"/"$${VERSION}"/"$${PRODUCT}"_"$${VERSION}"_SHA256SUMS
  log "INFO" "Downloading Boundary Enterprise binary checksum signature file"
  sudo curl -Os https://releases.hashicorp.com/"$${PRODUCT}"/"$${VERSION}"/"$${PRODUCT}"_"$${VERSION}"_SHA256SUMS.sig
  log "INFO" "Verifying the signature file is untampered."
  gpg --verify "$${PRODUCT}"_"$${VERSION}"_SHA256SUMS.sig "$${PRODUCT}"_"$${VERSION}"_SHA256SUMS
  log "INFO" "Using sha256sum to verify the checksum of the $${PRODUCT} binary."
  sha256sum -c "$${PRODUCT}"_"$${VERSION}"_SHA256SUMS --ignore-missing
  log "INFO" "Checksum verification passed for the $${PRODUCT} binary."

  sudo rm -f "$${PRODUCT}"_"$${VERSION}"_SHA256SUMS "$${PRODUCT}"_"$${VERSION}"_SHA256SUMS.sig
}

function install_boundary_binary {
  local os_arch="$1"

  log "INFO" "Deploying Boundary Enterprise binary to $BOUNDARY_DIR_BIN unzip and set permissions"
  sudo unzip -o "$${PRODUCT}"_"$${BOUNDARY_VERSION}"_"$${os_arch}".zip boundary -d $BOUNDARY_DIR_BIN
  sudo unzip -o "$${PRODUCT}"_"$${BOUNDARY_VERSION}"_"$${os_arch}".zip -x boundary -d $BOUNDARY_DIR_LICENSE
  sudo rm -f "$${PRODUCT}"_"$${BOUNDARY_VERSION}"_"$${os_arch}".zip

  sudo chmod 0755 $BOUNDARY_DIR_BIN/boundary
  sudo chown $BOUNDARY_USER:$BOUNDARY_GROUP $BOUNDARY_DIR_BIN/boundary
  sudo ln -sf $BOUNDARY_DIR_BIN/boundary /usr/local/bin/boundary

  log "INFO" "Boundary binary installed successfully at $BOUNDARY_DIR_BIN/boundary"
}

# retrieve_secret_from_sm writes one field of a Secrets Manager secret to an owner-only file. The value never
# sits in a shell variable.
function retrieve_secret_from_sm {
  local SECRET_ID="$1"
  local FIELD="$2"
  local DESTINATION_PATH="$3"

  log "INFO" "Retrieving '$FIELD' of secret '$SECRET_ID' from Secrets Manager."
  (
    umask 077
    curl -sS --fail -H "Accept: application/json" --config - "$SM_URL/api/v2/secrets/$SECRET_ID" <<EOF | jq -j --arg field "$FIELD" '.[$field] // empty' > "$DESTINATION_PATH"
header = "Authorization: Bearer $IAM_TOKEN"
EOF
  )
  sudo chown $BOUNDARY_USER:$BOUNDARY_GROUP $DESTINATION_PATH
  sudo chmod 400 $DESTINATION_PATH
}

# get_public_addr prints the address clients and downstream workers reach this worker on.
function get_public_addr {
%{ if worker_is_internal ~}
  hostname -I | awk '{print $1}'
%{ else ~}
  local metadata_url="http://api.metadata.cloud.ibm.com"
  local metadata_token floating_ip attempt

  # The floating IP is attached after the instance is created.
  for attempt in $(seq 1 60); do
    metadata_token="$(curl -sS --fail -X PUT "$metadata_url/identity/v1/token?version=2025-08-26" -H "Metadata-Flavor: ibm" -d '{"expires_in": 300}' | jq -r .access_token)"
    floating_ip="$(curl -sS --fail --config - "$metadata_url/metadata/v1/instance/network_interfaces?version=2025-08-26" <<EOF | jq -r '.network_interfaces[0].floating_ips[0].address // empty'
header = "Authorization: Bearer $metadata_token"
EOF
    )"
    if [[ -n "$floating_ip" ]]; then
      echo "$floating_ip"
      return 0
    fi
    sleep 5
  done
  return 1
%{ endif ~}
}

function generate_boundary_config {
  local PUBLIC_ADDR="$1"

  (
    umask 077
    cat > "$BOUNDARY_CONFIG_PATH" <<EOF
disable_mlock = true

worker {
  name              = "$(hostname -s)"
  public_addr       = "$PUBLIC_ADDR"
  initial_upstreams = ${jsonencode(initial_upstreams)}
%{ if enable_session_recording ~}

  recording_storage_path                       = "$BOUNDARY_DIR_BSR"
  recording_storage_minimum_available_capacity = "500MB"
%{ endif ~}

  tags {
%{ for key, values in worker_tags ~}
    ${key} = ${jsonencode(values)}
%{ endfor ~}
  }
}

listener "tcp" {
  address = "0.0.0.0:9202"
  purpose = "proxy"
}

events {
  observations_enabled = true
  sysevents_enabled    = true

  sink {
    name        = "events"
    event_types = ["system", "error", "observation"]
    format      = "cloudevents-json"

    file {
      path             = "$BOUNDARY_DIR_LOGS"
      file_name        = "events.log"
      rotate_bytes     = 104857600
      rotate_duration  = "24h"
      rotate_max_files = 7
    }
  }
}

kms "ibmkp" {
  purpose     = "worker-auth"
  api_key     = "$(cat $BOUNDARY_DIR_CONFIG/kms-api-key)"
  instance_id = "${kms_instance_id}"
  key_id      = "${worker_auth_key_id}"
  endpoint    = "${kms_endpoint}"
}
EOF
  )

  chown $BOUNDARY_USER:$BOUNDARY_GROUP "$BOUNDARY_CONFIG_PATH"
  chmod 400 "$BOUNDARY_CONFIG_PATH"
  # The configuration holds the key; nothing reads the copy again.
  rm -f "$BOUNDARY_DIR_CONFIG/kms-api-key"
}

function template_boundary_systemd {
  local kill_cmd=$(which kill)
  sudo bash -c "cat > $SYSTEMD_DIR/boundary.service" <<EOF
[Unit]
Description="HashiCorp Boundary - Identity-based access management for dynamic infrastructure"
Documentation=https://www.boundaryproject.io/docs
Requires=network-online.target
After=network-online.target
ConditionFileNotEmpty=$BOUNDARY_CONFIG_PATH

[Service]
User=$BOUNDARY_USER
Group=$BOUNDARY_GROUP
ProtectSystem=full
ProtectHome=read-only
PrivateTmp=yes
PrivateDevices=yes
ExecStart=$BOUNDARY_DIR_BIN/boundary server -config=$BOUNDARY_CONFIG_PATH
ExecReload=$${kill_cmd} --signal HUP \$MAINPID
KillMode=process
KillSignal=SIGINT
Restart=on-failure
RestartSec=5
TimeoutStopSec=30
LimitNOFILE=65536
LimitMEMLOCK=infinity

[Install]
WantedBy=multi-user.target
EOF
}

function start_enable_boundary {
  sudo systemctl daemon-reload
  sudo systemctl enable boundary
  sudo systemctl start boundary
}

# A worker's health endpoint answers before the worker has an upstream, so the process is checked instead.
function wait_for_boundary {
  sleep 15
  systemctl is-active --quiet boundary
}

main() {
  log "INFO" "Beginning custom_data script."
  OS_ARCH=$(detect_architecture)
  log "INFO" "Detected system architecture is '$OS_ARCH'."
  OS_DISTRO=$(detect_os_distro)
  log "INFO" "Detected OS distro is '$OS_DISTRO'."

  log "INFO" "Refusing password logins over SSH"
  configure_sshd

  log "INFO" "Installing $REQUIRED_PACKAGES $ADDITIONAL_PACKAGES"
  install_packages "$OS_DISTRO"

  log "INFO" "Requesting an IAM token"
  IAM_TOKEN="$(get_iam_token)"

  log "INFO" "Installing the IBM Cloud Logs agent"
  install_logs_agent "$OS_DISTRO"

  log "INFO" "Creating Boundary system user and group"
  user_group_create

  log "INFO" "Creating directories for Boundary config and logs"
  directory_create

  log "INFO" "Verifying and installing Boundary"
  checksum_verify "$OS_ARCH"
  install_boundary_binary "$OS_ARCH"

  log "INFO" "Retrieving the worker's secret from Secrets Manager"
  retrieve_secret_from_sm "${sm_kms_api_key_secret}" "payload" "$BOUNDARY_DIR_CONFIG/kms-api-key"
  unset IAM_TOKEN
  remove_iam_token_request

  log "INFO" "Finding the address this worker advertises"
  if ! PUBLIC_ADDR="$(get_public_addr)"; then
    log "ERROR" "No floating IP appeared in the metadata service within 300 seconds."
    exit_script 1
  fi
  log "INFO" "The worker advertises $PUBLIC_ADDR."

  log "INFO" "Generating Boundary config file"
  generate_boundary_config "$PUBLIC_ADDR"

  log "INFO" "Generating Boundary systemd unit file"
  template_boundary_systemd

  log "INFO" "Starting Boundary"
  start_enable_boundary

  log "INFO" "Checking that Boundary is running"
  wait_for_boundary || exit_script 1

  exit_script 0
}

main "$@"
