FROM debian:bookworm-slim

RUN export DEBIAN_FRONTEND=noninteractive && \
    apt-get update && apt-get -y install --no-install-recommends \ 
    ca-certificates \
    bash-completion \
    curl \
    python3 \
    python3-pip \
    make && \
    apt-get clean all

ARG TERRAFORM_VERSION=1.9.8
RUN apt-get update && apt-get -y install --no-install-recommends unzip openssh-client && apt-get clean all && \
    arch=$(dpkg --print-architecture) && \
    curl -fsSLo /tmp/tf.zip https://releases.hashicorp.com/terraform/${TERRAFORM_VERSION}/terraform_${TERRAFORM_VERSION}_linux_${arch}.zip && \
    unzip /tmp/tf.zip -d /usr/local/bin && rm /tmp/tf.zip

RUN pip3 install --break-system-packages --upgrade pip; \
    pip3 install --break-system-packages ansible oci-cli

COPY ./scripts/ /scripts
RUN chmod +x /scripts/*

WORKDIR /code
ENTRYPOINT /scripts/oci.entrypoint.sh