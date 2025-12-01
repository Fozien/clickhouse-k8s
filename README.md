# ClickHouse в Kubernetes

Сингл-инстанс развертывание ClickHouse в Kubernetes с помощью Helm.

## Требования

- Kubernetes (minikube/kind)
- kubectl
- Helm 3.x

## Конфигурация

Параметры в `clickhouse/values.yaml`:
```yaml
# Версия ClickHouse
clickhouse:
  version: "25.11"

# Пользователи и пароли
users:
  default:
    password: "changeme"
  admin:
    password: "admin123"
  analytics:
    password: "analytics456"

# Ресурсы
resources:
  limits:
    cpu: 1000m
    memory: 2Gi

# Хранилище
persistence:
  size: 10Gi
```

## Использование
```bash
# Подключиться к ClickHouse
kubectl exec -it $(kubectl get pods -l app.kubernetes.io/name=clickhouse -o jsonpath='{.items[0].metadata.name}') -- clickhouse-client

# Проброс порта для HTTP API
kubectl port-forward svc/clickhouse-release 8123:8123
curl http://localhost:8123/ping

# Логи
kubectl logs -l app.kubernetes.io/name=clickhouse -f
```

## Управление
```bash
# Установка
./deploy.sh

# Обновление версии
helm upgrade clickhouse-release clickhouse/ --set clickhouse.version=24.8

# Удаление
./cleanup.sh
```

## Структура
```
clickhouse-k8s/
├── clickhouse/
│   ├── Chart.yaml
│   ├── values.yaml
│   └── templates/
├── deploy.sh
└── cleanup.sh
```

## Автор

Кравец Н.А.