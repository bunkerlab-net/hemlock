if k8s_context() != 'kind-hemlock':
    fail('Use scripts/cluster-up.sh and the kind-hemlock context.')

docker_build('ghcr.io/bunkerlab-net/hemlock', '.', only=['crates', 'package.lock', 'workspace.blood'])
watch_file('deploy/helm/hemlock')
local(['helm', 'dependency', 'build', 'deploy/helm/hemlock'])
# A server dry run reads the generated database password back from the cluster.
k8s_yaml(local(['helm', '--kube-context', 'kind-hemlock', 'template', 'hemlock', 'deploy/helm/hemlock',
                '--dry-run=server', '--namespace', 'hemlock', '--values', 'deploy/kind/values.yaml']))
k8s_resource('hemlock', resource_deps=['hemlock-postgresql'])
