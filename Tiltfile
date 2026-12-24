if k8s_context() != 'kind-hemlock':
    fail('Use scripts/cluster-up.sh and the kind-hemlock context.')

# The database is named hemlock, so Tilt would hide that word in every log line.
secret_settings(disable_scrub=True)
docker_build('ghcr.io/bunkerlab-net/hemlock', '.', only=['LICENSE', 'packages', 'package.lock', 'workspace.blood'])
# The dependency command writes to charts/, so watching the whole chart would never settle.
for path in ['deploy/helm/hemlock/Chart.yaml', 'deploy/helm/hemlock/values.yaml', 'deploy/helm/hemlock/templates', 'deploy/kind/values.yaml',
             'deploy/mailpit/Chart.yaml']:
    watch_file(path)
local(['helm', 'dependency', 'update', 'deploy/helm/hemlock'])
# A server dry run reads the generated database password back from the cluster.
# Without `--is-upgrade`, Helm refuses objects that an earlier Tilt run left there.
objects = decode_yaml_stream(local(['helm', '--kube-context', 'kind-hemlock', 'template', 'hemlock', 'deploy/helm/hemlock',
                                    '--dry-run=server', '--is-upgrade', '--namespace', 'hemlock', '--values', 'deploy/kind/values.yaml']))
# The PostgreSQL subchart leaves the namespace to `helm install`, which Tilt doesn't use.
for object in objects:
    object['metadata'].setdefault('namespace', 'hemlock')
k8s_yaml(encode_yaml_stream(objects))
k8s_resource('hemlock', resource_deps=['hemlock-postgresql'])

# Mailpit catches the mails. In the cluster its address is mailpit-smtp, port 25.
local(['helm', 'dependency', 'update', 'deploy/mailpit'])
k8s_yaml(local(['helm', 'template', 'mailpit', 'deploy/mailpit', '--namespace', 'hemlock']))
k8s_resource('mailpit', port_forwards=port_forward(8025, name='Mails'))
