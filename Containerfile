FROM docker.io/debian:testing-slim

# Set environment
ENV TZ="Europe/Copenhagen"

# Pull ansible collection for personal setup and install
WORKDIR /builder

ARG NETSEC=false
ARG APPSEC=false
ARG FORENSICS=false
ARG BURP_COMMUNITY=true
ARG BURP_PRO=false
ARG DESKTOP=true

# git, ansible-core and python3-apt are needed at runtime by the embedded
# infijar-install CLI (cloning, running playbooks, the apt module), so they
# are installed by name and not left to the ansible metapackage.
RUN apt-get update && \
    DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        git \
        ansible \
        ansible-core \
        python3-apt \
    && \
    apt-get clean && \
    rm -rf /var/lib/apt/lists/*

COPY ./requirements.yml /builder/

# The collection source is resolved once here and feeds both steps below:
# ansible-galaxy installs from requirements.yml and /etc/infijar/install.conf
# records the commit this step resolved, with no second git ls-remote in
# between. With the recommended commit pin both steps use the identical
# commit. A branch or tag pin keeps a small window between this resolution
# and ansible-galaxy's own clone, which requirements.yml documents; prefer a
# commit pin. The pin resolves to its commit id here, preferring the branch
# and the peeled tag over the tag object, matching what a git checkout of
# the ref gives. The build also asserts that requirements.yml pins exactly
# one collection with an explicit version, so a missing pin fails the build
# instead of resolving 'HEAD'.
RUN collection_repo=$(python3 -c "import yaml; print(yaml.safe_load(open('requirements.yml'))['collections'][0]['name'])") && \
    collection_ref=$(python3 -c "import yaml; print(yaml.safe_load(open('requirements.yml'))['collections'][0]['version'])") && \
    [ "$(python3 -c "import yaml; print(len(yaml.safe_load(open('requirements.yml'))['collections']))")" -eq 1 ] && \
    [ -n "$collection_ref" ] && [ "$collection_ref" != "None" ] && \
    collection_commit=$(git ls-remote "$collection_repo" \
        "refs/heads/$collection_ref" "refs/tags/$collection_ref^{}" "refs/tags/$collection_ref" | \
        awk -v ref="$collection_ref" ' \
            $2 == "refs/heads/" ref { head = $1 } \
            $2 == "refs/tags/" ref "^{}" { peeled = $1 } \
            $2 == "refs/tags/" ref { tag = $1 } \
            END { \
                if (head) { print head } \
                else if (peeled) { print peeled } \
                else if (tag) { print tag } \
            } \
        ') && \
    if [ -z "$collection_commit" ]; then collection_commit="$collection_ref"; fi && \
    ansible-galaxy collection install -r requirements.yml && \
    mkdir -p /etc/infijar && \
    printf '# infijar-install reads repo and ref from this file.\nrepo=%s\nref=%s\n' "$collection_repo" "$collection_commit" > /etc/infijar/install.conf && \
    cat /etc/infijar/install.conf

COPY ./playbook.yml /builder/

RUN ansible-playbook playbook.yml \
    -e "target_user=root" \
    -e "target_user_home=/root" \
    -e "container=true" \
    -e "desktop=${DESKTOP}" \
    -e "build_netsec=${NETSEC}" \
    -e "build_appsec=${APPSEC}" \
    -e "build_forensics=${FORENSICS}" \
    -e "burp_community=${BURP_COMMUNITY}" \
    -e "burp_pro=${BURP_PRO}"

# The runtime infijar-install CLI. It depends on nothing under /builder.
COPY ./bin/infijar-install /usr/local/bin/infijar-install

RUN chmod 0755 /usr/local/bin/infijar-install

# Only the ansible metapackage and its prebuilt collections are removed.
# ansible-core, python3-apt and git were installed by name above, so they
# are manual packages and survive the autoremove. The apt lists are purged
# as well; the runtime install playbook refreshes the cache itself.
RUN apt-get purge -y \
        ansible \
    && \
    apt-get autoremove -y && \
    apt-get clean && \
    rm -rf /var/lib/apt/lists/* /builder /root/.ansible

WORKDIR /root

# Create entrypoint that drops into a shell
CMD [ "/bin/zsh" ]
