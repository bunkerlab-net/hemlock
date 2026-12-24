{{- define "hemlock.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "hemlock.fullname" -}}
{{- $name := include "hemlock.name" . -}}
{{- $full := .Release.Name -}}
{{- if not (contains $name $full) }}{{ $full = printf "%s-%s" $full $name }}{{ end -}}
{{- default $full .Values.fullnameOverride | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "hemlock.selector" -}}
app.kubernetes.io/name: {{ include "hemlock.name" . | quote }}
app.kubernetes.io/instance: {{ .Release.Name | quote }}
{{- end -}}

{{- define "hemlock.metadata" -}}
{{- $ctx := .context -}}
{{- $labels := include "hemlock.selector" $ctx | fromYaml -}}
{{- $_ := set $labels "app.kubernetes.io/managed-by" $ctx.Release.Service -}}
{{- $_ := set $labels "helm.sh/chart" (printf "%s-%s" $ctx.Chart.Name $ctx.Chart.Version | replace "+" "_") -}}
name: {{ default (include "hemlock.fullname" $ctx) .name | quote }}
namespace: {{ $ctx.Release.Namespace | quote }}
labels:
  {{- merge $labels (default dict .labels) $ctx.Values.commonLabels | toYaml | nindent 2 }}
{{- with merge (dict) (default dict .annotations) $ctx.Values.commonAnnotations }}
annotations:
  {{- toYaml . | nindent 2 }}
{{- end }}
{{- end -}}

{{- define "hemlock.hostname" -}}
{{- $scheme := ternary "https" "http" .Values.gateway.tls.enabled -}}
{{- default (printf "%s://%s" $scheme .Values.gateway.host) .Values.hostname -}}
{{- end -}}

{{- define "hemlock.image" -}}
{{- $image := .Values.image -}}
{{- with default $image.registry .Values.global.imageRegistry }}{{ . }}/{{ end -}}
{{- $image.repository }}{{ if $image.digest }}@{{ $image.digest }}{{ else }}:{{ $image.tag }}{{ end -}}
{{- end -}}

{{- define "hemlock.serviceAccountName" -}}
{{- $fallback := ternary (include "hemlock.fullname" .) "default" .Values.serviceAccount.create -}}
{{- default $fallback .Values.serviceAccount.name -}}
{{- end -}}

{{- define "hemlock.postgresql.url" -}}
{{- $ctx := .context -}}
{{- $sub := $ctx.Subcharts.postgresql -}}
{{- $auth := $ctx.Values.postgresql.auth -}}
{{- $host := printf "%s.%s.svc.%s" (include "postgres.fullname" $sub) $ctx.Release.Namespace $ctx.Values.clusterDomain -}}
{{- $password := .password | urlquery | replace "+" "%20" -}}
{{- printf "postgres://%s:%s@%s:%v/%s" $auth.username $password $host $sub.Values.service.port $auth.database -}}
{{- end -}}

{{- define "hemlock.databaseSecret" -}}
{{- $own := dict "name" .Values.postgresql.userDatabase.existingSecret "key" "url" -}}
{{- $external := dict "name" .Values.database.existingSecret "key" .Values.database.existingSecretKey -}}
{{- ternary $own $external .Values.postgresql.enabled | toYaml -}}
{{- end -}}

{{- define "hemlock.probe" -}}
{{- $probe := index .context.Values .name -}}
{{- $custom := index .context.Values (printf "custom%s" (title .name)) -}}
{{- if or $custom $probe.enabled }}
{{ .name }}:
  {{- if $custom }}
  {{- toYaml $custom | nindent 2 }}
  {{- else }}
  httpGet: {path: {{ .path }}, port: http-management}
  {{- omit $probe "enabled" | toYaml | nindent 2 }}
  {{- end }}
{{- end }}
{{- end -}}

{{- define "hemlock.affinity" -}}
{{- range $key, $preset := dict "podAffinity" .Values.podAffinityPreset "podAntiAffinity" .Values.podAntiAffinityPreset }}
{{- if $preset }}
{{- $term := dict "topologyKey" "kubernetes.io/hostname" "labelSelector" (dict "matchLabels" (include "hemlock.selector" $ | fromYaml)) }}
{{ $key }}:
  {{- if eq $preset "soft" }}
  preferredDuringSchedulingIgnoredDuringExecution:
    - weight: 100
      podAffinityTerm:
        {{- toYaml $term | nindent 8 }}
  {{- else }}
  requiredDuringSchedulingIgnoredDuringExecution:
    {{- toYaml (list $term) | nindent 4 }}
  {{- end }}
{{- end }}
{{- end }}
{{- with .Values.nodeAffinityPreset }}
{{- if .type }}
{{- $match := dict "key" (required "set nodeAffinityPreset.key" .key) "operator" "In" "values" (required "set nodeAffinityPreset.values" .values) }}
nodeAffinity:
  {{- if eq .type "soft" }}
  preferredDuringSchedulingIgnoredDuringExecution:
    - weight: 100
      preference:
        matchExpressions:
          {{- toYaml (list $match) | nindent 10 }}
  {{- else }}
  requiredDuringSchedulingIgnoredDuringExecution:
    nodeSelectorTerms:
      - matchExpressions:
          {{- toYaml (list $match) | nindent 10 }}
  {{- end }}
{{- end }}
{{- end }}
{{- end -}}
