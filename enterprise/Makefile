# OpenClaw Quiz Bot — Deployment Helper
# Usage: make upload-gateway  (then on EC2: make setup-ec2)
#        make port-forward     (local terminal)
#        make token             (local terminal)
#        make open              (opens browser)

STACK_NAME    ?= openclaw-quiz
REGION        ?= us-east-1
AWS           := AWS_PROFILE=oc_dev aws
S3_BUCKET     := openclaw-tenants-749534910955
INSTANCE_ID   := $(shell $(AWS) cloudformation describe-stacks \
                   --stack-name $(STACK_NAME) --region $(REGION) \
                   --query 'Stacks[0].Outputs[?OutputKey==`InstanceId`].OutputValue' \
                   --output text 2>/dev/null)
RUNTIME_ID    := $(shell $(AWS) ssm get-parameter \
                   --name /openclaw/$(STACK_NAME)/runtime-id \
                   --query Parameter.Value --output text \
                   --region $(REGION) 2>/dev/null)

# ---------- Local commands ----------

## Upload gateway scripts to S3 so EC2 can pull them
upload-gateway:
	$(AWS) s3 cp gateway/tenant_router.py s3://$(S3_BUCKET)/_shared/gateway/tenant_router.py --region $(REGION)
	$(AWS) s3 cp gateway/bedrock_proxy_h2.js s3://$(S3_BUCKET)/_shared/gateway/bedrock_proxy_h2.js --region $(REGION)
	@echo "Done. Now SSM into EC2 and run: make setup-ec2"

## SSM shell into the EC2 gateway instance
ssm:
	$(AWS) ssm start-session --target $(INSTANCE_ID) --region $(REGION)

## Port-forward localhost:18789 to EC2 gateway (keep terminal open)
port-forward:
	$(AWS) ssm start-session \
	  --target $(INSTANCE_ID) \
	  --region $(REGION) \
	  --document-name AWS-StartPortForwardingSession \
	  --parameters '{"portNumber":["18789"],"localPortNumber":["18789"]}'

## Print the gateway access token
token:
	@$(AWS) ssm get-parameter \
	  --name /openclaw/$(STACK_NAME)/gateway-token \
	  --with-decryption --query Parameter.Value \
	  --output text --region $(REGION)

## Print the full Web UI URL with token
url:
	@echo "http://localhost:18789/?token=$$($(AWS) ssm get-parameter \
	  --name /openclaw/$(STACK_NAME)/gateway-token \
	  --with-decryption --query Parameter.Value \
	  --output text --region $(REGION))"

## Open Web UI in default browser
open:
	@open "http://localhost:18789/?token=$$($(AWS) ssm get-parameter \
	  --name /openclaw/$(STACK_NAME)/gateway-token \
	  --with-decryption --query Parameter.Value \
	  --output text --region $(REGION))"

## Show stack status and key info
status:
	@echo "Stack:      $(STACK_NAME)"
	@echo "Region:     $(REGION)"
	@echo "Instance:   $(INSTANCE_ID)"
	@echo "Runtime:    $(RUNTIME_ID)"
	@$(AWS) cloudformation describe-stacks --stack-name $(STACK_NAME) --region $(REGION) \
	  --query 'Stacks[0].StackStatus' --output text

# ---------- EC2 commands (run after SSM into instance) ----------

## Pull gateway scripts from S3 and start tenant router + H2 proxy (run on EC2)
setup-ec2:
	aws s3 cp s3://$(S3_BUCKET)/_shared/gateway/tenant_router.py ~/tenant_router.py --region $(REGION)
	aws s3 cp s3://$(S3_BUCKET)/_shared/gateway/bedrock_proxy_h2.js ~/bedrock_proxy_h2.js --region $(REGION)
	pip3 install --break-system-packages boto3 requests 2>/dev/null || pip3 install boto3 requests
	STACK_NAME=$(STACK_NAME) AWS_REGION=$(REGION) AGENTCORE_RUNTIME_ID=$(RUNTIME_ID) \
	  nohup python3 ~/tenant_router.py > /tmp/tenant-router.log 2>&1 &
	STACK_NAME=$(STACK_NAME) AWS_REGION=$(REGION) \
	  nohup node ~/bedrock_proxy_h2.js > /tmp/h2-proxy.log 2>&1 &
	@echo "Tenant Router and H2 Proxy started. Check logs:"
	@echo "  tail -f /tmp/tenant-router.log"
	@echo "  tail -f /tmp/h2-proxy.log"

# ---------- Cleanup ----------

## Delete everything (runtime + stack)
destroy:
	$(AWS) bedrock-agentcore-control delete-agent-runtime --agent-runtime-id $(RUNTIME_ID) --region $(REGION) || true
	$(AWS) cloudformation delete-stack --stack-name $(STACK_NAME) --region $(REGION)
	@echo "Stack deletion initiated. Run 'make status' to check progress."

.PHONY: upload-gateway ssm port-forward token url open status setup-ec2 destroy
