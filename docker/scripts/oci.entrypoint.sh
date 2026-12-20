#!/bin/bash

# First pass as root: create a user matching the host UID/GID, then re-run this script as that user,
# so files written in /code and ~/.oci keep the host ownership.
if [ "$(id -u)" = "0" ]; then
    groupadd -o -g "${HOST_GID}" oci 2>/dev/null
    id oci >/dev/null 2>&1 || useradd -o -u "${HOST_UID}" -g "${HOST_GID}" -d /home/oci -s /bin/bash oci
    mkdir -p /home/oci/history
    mkdir -p /home/oci/.oci
    # ~/.oci is a host mount that Docker may have created as root
    chown "${HOST_UID}:${HOST_GID}" /home/oci /home/oci/history /home/oci/.oci
    exec setpriv --reuid="${HOST_UID}" --regid="${HOST_GID}" --init-groups env HOME=/home/oci USER=oci "$0"
fi

if [ -d "/host-ssh" ]; then
    echo "Installing private ssh keys..."
    mkdir -p /home/oci/.ssh
    cp -R /host-ssh/* /home/oci/.ssh
    chmod -R 600 /home/oci/.ssh/*.key
    chmod 600 /home/oci/.ssh/config 2>/dev/null
fi

echo "Configuring OCI CLI"
mkdir -p /home/oci/.oci
if [ ! -f /home/oci/.oci/config ]; then
    cat > /home/oci/.oci/config <<EOF
[DEFAULT]
user=${USER_OCID}
fingerprint=${FINGERPRINT}
tenancy=${TENANCY_OCID}
region=${REGION}
key_file=${PRIVATE_KEY_PATH}
EOF
    chmod 600 /home/oci/.oci/config
fi

echo "Installing Ansible requirements"
cd /code/oci-free/configuration
ansible-galaxy install -r requirements.yml

echo "Initializing Terraform"
cd /code/oci-free/infrastructure
export TF_VAR_tenancy_ocid=${TENANCY_OCID}
export TF_VAR_region=${REGION}
export TF_VAR_instance_public_key_path=${INSTANCE_PUBLIC_KEY_NAME}
terraform init -input=false

if [ ! -f /home/oci/.bashrc ]; then
    cat > /home/oci/.bashrc <<'EOF'
[ -f /usr/share/bash-completion/bash_completion ] && . /usr/share/bash-completion/bash_completion
complete -C /usr/local/bin/terraform terraform
EOF
fi

cd /code/oci-free
exec bash
