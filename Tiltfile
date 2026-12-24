if k8s_context() != 'kind-hemlock':
    fail('Use scripts/cluster-up.sh and the kind-hemlock context.')

k8s_yaml('deploy/kind/postgres.yaml')
docker_build('ghcr.io/bunkerlab-net/hemlock', '.', only=['crates', 'package.lock', 'workspace.blood'])
watch_file('deploy/helm/hemlock')
k8s_yaml(local(['helm', '--kube-context', 'kind-hemlock', 'template', 'hemlock',
                'deploy/helm/hemlock', '--namespace', 'hemlock', '--set', 'logFormat=pretty']))
k8s_resource('hemlock', resource_deps=['postgres'])
