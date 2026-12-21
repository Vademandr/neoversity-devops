{{- define "django.database" -}}
- name: DB_HOST
  valueFrom:
    secretKeyRef:
      name: {{ required "Set databaseSecret" .Values.databaseSecret | quote }}
      key: DB_HOST
- name: DB_PASSWORD
  valueFrom:
    secretKeyRef:
      name: {{ .Values.databaseSecret | quote }}
      key: DB_PASSWORD
- name: DB_SSLMODE
  value: require
{{- end -}}
