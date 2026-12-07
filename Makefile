.PHONY: deploy release-v2 status dashboard clean

deploy:
	./scripts/deploy.sh

.PHONY: deploy-mesh
deploy-mesh:
	bash ./scripts/deploy-mesh.sh

release-v2:
	./scripts/release-v2.sh

status:
	kubectl argo rollouts get rollout bluegreen-demo -n rollout-demo
	kubectl argo rollouts get rollout canary-demo -n rollout-demo

dashboard:
	./scripts/open-dashboard.sh

clean:
	./scripts/reset-demo.sh
