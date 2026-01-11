#!/bin/bash
set -ex
repos=("latest" "alpha" "stable" "prime", "optimus")
if [[ ! ${repos[*]} =~ ${CORRAL_rancher_chart_repo} ]]; then
  echo 'Error: `rancher_chart_repo` must be one of ["latest", "alpha", "stable", "prime", "optimus"]'
  exit 1
fi

CORRAL_rancher_host=${CORRAL_rancher_host:="${CORRAL_fqdn}"}
CORRAL_rancher_version=${CORRAL_rancher_version:=$(helm search repo rancher-latest/rancher -o json | jq -r .[0].version)}
minor_version=$(echo "$CORRAL_kubernetes_version" | cut -d. -f2)

kubectl create namespace cattle-system

community=("latest" "alpha" "stable")

# Determine if this is a Prime installation
IS_PRIME=false
if [[ "$CORRAL_rancher_chart_repo" == "prime" ]]; then
  IS_PRIME=true
elif [[ "$CORRAL_rancher_chart_url" == "https://charts.optimus.rancher.io/server-charts" ]] || [[ "$CORRAL_rancher_chart_url" == "https://charts.optimus.rancher.io/server-charts/" ]]; then
  # optimus_prime and alpha_prime use optimus URL (with or without trailing slash)
  IS_PRIME=true
fi

if [ "$minor_version" -gt 24 ]; then
    
    args=("--install" "--create-namespace")

    if [[ -z "${CORRAL_rancher_host}" ]]; then
      args+=("--set hostname=${CORRAL_rancher_host}" "--version ${CORRAL_rancher_version}")
    else
      args+=("--set hostname=${CORRAL_rancher_host}" "--version ${CORRAL_rancher_version}")
    fi

    if [[ -n "${CORRAL_rancher_image}" ]]; then
      args+=("--set rancherImage=${CORRAL_rancher_image}")
    fi

    if [[ -n "${CORRAL_rancher_image_tag}" ]]; then
      args+=("--set rancherImageTag=${CORRAL_rancher_image_tag}")
    fi

    if [[ -n "${CORRAL_env_var_map}" ]]; then
      STRIPPED=$(echo "${CORRAL_env_var_map}" | tr -d '[]' | tr -d '"' | tr -d ,)
      COUNT=0
      IFS=' '
      read -ra NEWARRAY <<< "$STRIPPED"
      for i in "${NEWARRAY[@]}"; do
        IFS='|'
        read -ra ADDR <<< "$i"
        if [[ "${ADDR[0]}" == "RANCHER_PRIME" ]]; then
          ADDR[1]=$(echo "${ADDR[1]}" | sed 's/true/\\"true\\"/g')
        fi
        args+=("--set extraEnv[${COUNT}].name=${ADDR[0]} --set extraEnv[${COUNT}].value=${ADDR[1]}")
        COUNT=$((COUNT+1))
      done
    fi

    if [[ -n "${CORRAL_bootstrap_password}" ]]; then
      args+=("--set bootstrapPassword=${CORRAL_bootstrap_password}")
    fi

    # Determine chart name: use rancher-prime for Prime repos, rancher for community
    if [[ "$IS_PRIME" == "true" ]]; then
      args+=("--devel" "--wait" "-n cattle-system" "rancher rancher-${CORRAL_rancher_chart_repo}/rancher-prime")
    else
      args+=("--devel" "--wait" "-n cattle-system" "rancher rancher-${CORRAL_rancher_chart_repo}/rancher")
    fi

    if [[  ${community[*]} =~ ${CORRAL_rancher_chart_repo} ]]; then
      helm repo add "rancher-$CORRAL_rancher_chart_repo" "$CORRAL_rancher_chart_url$CORRAL_rancher_chart_repo"
    fi

    if [[ "$CORRAL_rancher_chart_repo" == "prime" ]]; then
      helm repo add "rancher-prime" "https://charts.rancher.com/server-charts/prime"
    fi

    if [[ "$CORRAL_rancher_chart_url" == "https://charts.optimus.rancher.io/server-charts" ]] || [[ "$CORRAL_rancher_chart_url" == "https://charts.optimus.rancher.io/server-charts/" ]]; then
      if [[ "$CORRAL_rancher_chart_repo" == "alpha" ]]; then
        helm repo add "rancher-alpha" "https://charts.optimus.rancher.io/server-charts/alpha"
      elif [[ "$CORRAL_rancher_chart_repo" == "latest" ]]; then
        helm repo add "rancher-latest" "https://charts.optimus.rancher.io/server-charts/latest"
      fi
    fi

    helm repo update

    eval "helm upgrade ${args[*]}"
else
    # For k8s <= 24, determine chart name based on Prime status
    if [[ "$IS_PRIME" == "true" ]]; then
      helm upgrade --install rancher rancher-${CORRAL_rancher_chart_repo}/rancher-prime --namespace cattle-system --set hostname=$CORRAL_rancher_host --version=$CORRAL_rancher_version --set proxy=http://$CORRAL_registry_private_ip:3219 --set noProxy=localhost\\,127.0.0.0/8\\,10.0.0.0/8\\,172.0.0.0/8\\,192.168.0.0/16\\,.svc\\,.cluster.local\\,cattle-system.svc\\,169.254.169.254
    else
      helm upgrade --install rancher rancher-$CORRAL_rancher_chart_repo/rancher --namespace cattle-system --set hostname=$CORRAL_rancher_host --version=$CORRAL_rancher_version --set proxy=http://$CORRAL_registry_private_ip:3219 --set noProxy=localhost\\,127.0.0.0/8\\,10.0.0.0/8\\,172.0.0.0/8\\,192.168.0.0/16\\,.svc\\,.cluster.local\\,cattle-system.svc\\,169.254.169.254
    fi
fi

echo "corral_set rancher_version=$CORRAL_rancher_version"
echo "corral_set rancher_host=$CORRAL_rancher_host"
