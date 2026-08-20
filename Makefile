.PHONY: up status down kubectl headlamp headlamp-token headlamp-admin-token metrics-server

up:
	./scripts/up.sh

status:
	./scripts/status.sh

down:
	./scripts/down.sh

kubectl:
	./scripts/kubectl.sh get nodes -o wide

headlamp:
	./scripts/install-headlamp.sh

headlamp-token:
	./scripts/headlamp-token.sh

headlamp-admin-token:
	./scripts/headlamp-admin-token.sh

metrics-server:
	./scripts/install-metrics-server.sh
