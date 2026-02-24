# AWS Enterprise Deployment Design

## Architecture Overview

### High-Level Architecture

```
Internet → CloudFront → ALB → WAF → ECS Fargate → RDS/ElastiCache
                                  ↓
                              Cognito (AD Integration)
                                  ↓
                              BigQuery (Cross-Cloud)
```

### Component Architecture

```
┌─────────────────────────────────────────────────────────────────┐
│                        AWS Cloud                                │
│                                                                 │
│  ┌─────────────────┐    ┌─────────────────┐                   │
│  │   CloudFront    │    │      Route53    │                   │
│  │      (CDN)      │    │      (DNS)      │                   │
│  └─────────────────┘    └─────────────────┘                   │
│           │                       │                            │
│  ┌─────────────────┐    ┌─────────────────┐                   │
│  │      ALB        │    │      WAF        │                   │
│  │ (Load Balancer) │    │  (Web Firewall) │                   │
│  └─────────────────┘    └─────────────────┘                   │
│           │                                                    │
│  ┌─────────────────────────────────────────┐                  │
│  │              VPC                        │                  │
│  │  ┌─────────────┐    ┌─────────────┐    │                  │
│  │  │   Public    │    │   Private   │    │                  │
│  │  │   Subnet    │    │   Subnet    │    │                  │
│  │  │             │    │             │    │                  │
│  │  │    NAT      │    │ ECS Fargate │    │                  │
│  │  │  Gateway    │    │  (App)      │    │                  │
│  │  └─────────────┘    └─────────────┘    │                  │
│  │                              │         │                  │
│  │  ┌─────────────┐    ┌─────────────┐    │                  │
│  │  │   Cognito   │    │    RDS      │    │                  │
│  │  │    (Auth)   │    │ (Sessions)  │    │                  │
│  │  └─────────────┘    └─────────────┘    │                  │
│  │                              │         │                  │
│  │  ┌─────────────┐    ┌─────────────┐    │                  │
│  │  │ ElastiCache │    │   Secrets   │    │                  │
│  │  │  (Caching)  │    │  Manager    │    │                  │
│  │  └─────────────┘    └─────────────┘    │                  │
│  └─────────────────────────────────────────┘                  │
│                                                               │
│  ┌─────────────────┐    ┌─────────────────┐                   │
│  │   CloudWatch    │    │   CloudTrail    │                   │
│  │  (Monitoring)   │    │   (Auditing)    │                   │
│  └─────────────────┘    └─────────────────┘                   │
└─────────────────────────────────────────────────────────────────┘
                                │
                    ┌─────────────────┐
                    │  Google Cloud   │
                    │    BigQuery     │
                    │  (Data Source)  │
                    └─────────────────┘
```

## 1. Compute & Application Layer

### 1.1 Amazon ECS Fargate
**Choice Rationale**: Serverless container platform eliminates server management while providing enterprise features.

**Configuration**:
- **Service**: ECS Service with auto-scaling (2-10 tasks)
- **Task Definition**: 
  - CPU: 1 vCPU (1024 units)
  - Memory: 2 GB (2048 MB)
  - Container: Python Flask application
- **Health Checks**: HTTP health endpoint `/health`
- **Auto Scaling**: Target CPU utilization 70%

**Container Configuration**:
```dockerfile
# Enhanced Dockerfile for AWS deployment
FROM python:3.11-slim

# Security: Non-root user
RUN groupadd -r appuser && useradd -r -g appuser appuser

WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY . .
RUN chown -R appuser:appuser /app
USER appuser

# Health check endpoint
HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
  CMD curl -f http://localhost:8080/health || exit 1

EXPOSE 8080
CMD ["gunicorn", "--bind", "0.0.0.0:8080", "--workers", "4", "server:app"]
```

### 1.2 Application Load Balancer (ALB)
**Configuration**:
- **Scheme**: Internet-facing
- **Listeners**: HTTPS (443) with SSL termination
- **Target Groups**: ECS tasks on port 8080
- **Health Checks**: `/health` endpoint
- **Sticky Sessions**: Enabled for user sessions

## 2. Authentication & Authorization

### 2.1 Amazon Cognito User Pool
**Configuration**:
- **Identity Provider**: SAML 2.0 integration with Active Directory
- **MFA**: Required for all users
- **Password Policy**: Corporate standards
- **Session Duration**: 8 hours with refresh tokens

**SAML Configuration**:
```json
{
  "ProviderName": "CorporateAD",
  "ProviderType": "SAML",
  "AttributeMapping": {
    "email": "http://schemas.xmlsoap.org/ws/2005/05/identity/claims/emailaddress",
    "given_name": "http://schemas.xmlsoap.org/ws/2005/05/identity/claims/givenname",
    "family_name": "http://schemas.xmlsoap.org/ws/2005/05/identity/claims/surname",
    "custom:groups": "http://schemas.microsoft.com/ws/2008/06/identity/claims/groups"
  }
}
```

### 2.2 Role-Based Access Control (RBAC)
**Role Definitions**:

| Role | AD Groups | Permissions |
|------|-----------|-------------|
| **Viewer** | `COMPASS-Viewers` | Read-only access to analysis results |
| **Analyst** | `COMPASS-Analysts` | Full analysis access, export capabilities |
| **Manager** | `COMPASS-Managers` | All analyst permissions + user management |
| **Administrator** | `COMPASS-Admins` | Full system access + configuration |

**Implementation**:
- JWT tokens include group claims
- Middleware validates permissions per endpoint
- UI components conditionally rendered based on role

### 2.3 Session Management
**Configuration**:
- **Session Store**: Amazon ElastiCache (Redis)
- **Session Timeout**: 8 hours idle, 12 hours absolute
- **Concurrent Sessions**: Max 3 per user
- **Session Security**: HttpOnly, Secure, SameSite cookies

## 3. Security Implementation

### 3.1 Network Security
**VPC Configuration**:
- **CIDR**: 10.0.0.0/16
- **Public Subnets**: 10.0.1.0/24, 10.0.2.0/24 (Multi-AZ)
- **Private Subnets**: 10.0.10.0/24, 10.0.20.0/24 (Multi-AZ)
- **NAT Gateway**: For outbound internet access from private subnets

**Security Groups**:
```yaml
ALB-SG:
  Ingress:
    - Port: 443, Source: 0.0.0.0/0 (HTTPS)
    - Port: 80, Source: 0.0.0.0/0 (HTTP redirect)
  Egress:
    - Port: 8080, Destination: ECS-SG

ECS-SG:
  Ingress:
    - Port: 8080, Source: ALB-SG
  Egress:
    - Port: 443, Destination: 0.0.0.0/0 (HTTPS)
    - Port: 5432, Destination: RDS-SG
    - Port: 6379, Destination: ElastiCache-SG

RDS-SG:
  Ingress:
    - Port: 5432, Source: ECS-SG
```

### 3.2 AWS WAF Configuration
**Rule Sets**:
- **AWS Managed Rules**: Core Rule Set, Known Bad Inputs
- **Rate Limiting**: 2000 requests per 5 minutes per IP
- **Geo Blocking**: Block requests from high-risk countries
- **Custom Rules**: Block common attack patterns

### 3.3 SSL/TLS Configuration
- **Certificate**: AWS Certificate Manager (ACM)
- **TLS Version**: 1.2 minimum
- **Cipher Suites**: Strong ciphers only
- **HSTS**: Enabled with 1-year max-age

## 4. Data Layer

### 4.1 Cross-Cloud Data Access (BigQuery)
**Service Account Configuration**:
- **GCP Service Account**: Stored in AWS Secrets Manager
- **Permissions**: BigQuery Data Viewer, Job User
- **Key Rotation**: Automated 90-day rotation

**Connection Strategy**:
```python
# Enhanced BigQuery client with AWS integration
import boto3
from google.cloud import bigquery
from google.oauth2 import service_account

def get_bigquery_client():
    # Retrieve credentials from AWS Secrets Manager
    secrets_client = boto3.client('secretsmanager')
    secret = secrets_client.get_secret_value(SecretId='bigquery-credentials')
    credentials_info = json.loads(secret['SecretString'])
    
    credentials = service_account.Credentials.from_service_account_info(
        credentials_info
    )
    return bigquery.Client(credentials=credentials)
```

### 4.2 Caching Strategy
**ElastiCache (Redis) Configuration**:
- **Node Type**: cache.r6g.large
- **Cluster Mode**: Enabled for high availability
- **Encryption**: At rest and in transit
- **Backup**: Daily automated backups

**Caching Implementation**:
- **L1 Cache**: Application memory (5 minutes TTL)
- **L2 Cache**: Redis (30 minutes TTL)
- **Cache Keys**: `account:{account_number}:analysis`
- **Invalidation**: Time-based and manual triggers

### 4.3 Session Storage
**Amazon RDS PostgreSQL**:
- **Instance**: db.t3.medium (Multi-AZ)
- **Storage**: 100 GB GP2 with auto-scaling
- **Encryption**: At rest with KMS
- **Backups**: 7-day retention, automated

## 5. Model Context Protocol (MCP) Integration

### 5.1 MCP Server Implementation
**API Gateway Configuration**:
- **Type**: REST API with Lambda integration
- **Authentication**: API Key + IAM roles
- **Rate Limiting**: 1000 requests per minute per key
- **CORS**: Configured for MCP clients

**MCP Endpoints**:
```yaml
/mcp/v1/analyze:
  POST:
    description: "Analyze account churn risk"
    parameters:
      - account_number: integer
    responses:
      200: ChurnAnalysisResponse
      401: Unauthorized
      429: Rate Limited

/mcp/v1/accounts:
  GET:
    description: "List accessible accounts"
    parameters:
      - limit: integer (max 100)
      - offset: integer
    responses:
      200: AccountListResponse

/mcp/v1/health:
  GET:
    description: "MCP server health check"
    responses:
      200: HealthResponse
```

### 5.2 MCP Security
**API Key Management**:
- **Generation**: AWS Secrets Manager
- **Rotation**: Automated 30-day rotation
- **Scoping**: Role-based API key permissions
- **Monitoring**: CloudWatch metrics for usage

**Rate Limiting Strategy**:
- **Per API Key**: 1000 requests/minute
- **Per IP**: 100 requests/minute
- **Burst Capacity**: 2x normal rate for 1 minute
- **Throttling**: Exponential backoff responses

## 6. Monitoring & Observability

### 6.1 Application Performance Monitoring
**CloudWatch Configuration**:
- **Custom Metrics**: Response time, error rate, cache hit ratio
- **Dashboards**: Real-time application health
- **Alarms**: Response time > 2s, Error rate > 1%

**X-Ray Tracing**:
- **Sampling**: 10% of requests
- **Segments**: Database queries, external API calls
- **Service Map**: Visual request flow

### 6.2 Logging Strategy
**CloudWatch Logs**:
- **Application Logs**: Structured JSON format
- **Access Logs**: ALB access logs
- **Audit Logs**: Authentication and authorization events
- **Retention**: 30 days for application, 1 year for audit

**Log Format**:
```json
{
  "timestamp": "2024-01-26T10:30:00Z",
  "level": "INFO",
  "service": "compass-api",
  "user_id": "user123",
  "account_number": 1859,
  "action": "analyze_account",
  "duration_ms": 1250,
  "cache_hit": true
}
```

### 6.3 Security Monitoring
**AWS Security Hub**:
- **Compliance**: CIS AWS Foundations Benchmark
- **Findings**: Automated security issue detection
- **Integration**: GuardDuty, Inspector, Config

**CloudTrail Configuration**:
- **Data Events**: S3 bucket access
- **Management Events**: All API calls
- **Insight Events**: Unusual activity patterns
- **Retention**: 90 days in CloudWatch, 7 years in S3

## 7. Infrastructure as Code

### 7.1 AWS CDK Implementation
**Stack Structure**:
```
├── lib/
│   ├── network-stack.ts          # VPC, subnets, security groups
│   ├── compute-stack.ts          # ECS, ALB, auto-scaling
│   ├── auth-stack.ts             # Cognito, IAM roles
│   ├── data-stack.ts             # RDS, ElastiCache, Secrets
│   ├── monitoring-stack.ts       # CloudWatch, X-Ray, alarms
│   └── mcp-stack.ts              # API Gateway, Lambda
├── bin/
│   └── compass-deployment.ts     # Main CDK app
└── config/
    ├── dev.json                  # Development environment
    ├── staging.json              # Staging environment
    └── prod.json                 # Production environment
```

### 7.2 Environment Configuration
**Parameter Store Structure**:
```
/compass/dev/database/host
/compass/dev/database/port
/compass/dev/bigquery/project-id
/compass/dev/auth/cognito-pool-id
/compass/prod/database/host
/compass/prod/database/port
/compass/prod/bigquery/project-id
/compass/prod/auth/cognito-pool-id
```

## 8. Deployment Strategy

### 8.1 Blue-Green Deployment
**Process**:
1. Deploy new version to "green" environment
2. Run automated tests against green environment
3. Switch ALB target group to green environment
4. Monitor for 30 minutes
5. Terminate blue environment if successful

### 8.2 CI/CD Pipeline
**GitHub Actions Workflow**:
```yaml
name: Deploy COMPASS
on:
  push:
    branches: [main]

jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v3
      - name: Run tests
        run: |
          pip install -r requirements.txt
          pytest tests/
  
  deploy:
    needs: test
    runs-on: ubuntu-latest
    steps:
      - name: Deploy to AWS
        run: |
          cdk deploy --all --require-approval never
```

## 9. Cost Optimization

### 9.1 Resource Sizing
**Estimated Monthly Costs** (us-east-1):
- **ECS Fargate**: $50-200 (2-10 tasks)
- **ALB**: $20
- **RDS**: $100 (db.t3.medium Multi-AZ)
- **ElastiCache**: $80 (cache.r6g.large)
- **CloudFront**: $10-50 (based on usage)
- **Data Transfer**: $20-100 (BigQuery access)
- **Total**: ~$280-560/month

### 9.2 Cost Controls
- **Reserved Instances**: RDS and ElastiCache
- **Spot Instances**: Development environments
- **Auto Scaling**: Scale down during off-hours
- **Budget Alerts**: 80% and 100% of monthly budget

## 10. Disaster Recovery

### 10.1 Backup Strategy
- **RDS**: Automated daily backups, 7-day retention
- **Application Code**: Git repository with tags
- **Configuration**: Parameter Store backup
- **Secrets**: Secrets Manager automatic rotation

### 10.2 Recovery Procedures
- **RTO**: 4 hours (Recovery Time Objective)
- **RPO**: 1 hour (Recovery Point Objective)
- **Multi-AZ**: Automatic failover for database
- **Cross-Region**: Backup deployment in us-west-2

## Correctness Properties

### Property 1: Authentication Integrity
**Validates: Requirements 2.1, 2.2**
```
For all users U and requests R:
  authenticated(U, R) ⟹ valid_ad_credentials(U) ∧ active_session(U)
```

### Property 2: Authorization Consistency
**Validates: Requirements 2.3**
```
For all users U, resources S, and actions A:
  authorized(U, A, S) ⟹ has_role(U, required_role(A, S))
```

### Property 3: Data Access Security
**Validates: Requirements 3.2**
```
For all data access operations D:
  execute(D) ⟹ encrypted_in_transit(D) ∧ encrypted_at_rest(D) ∧ audit_logged(D)
```

### Property 4: Session Management
**Validates: Requirements 2.3**
```
For all sessions S:
  active(S) ⟹ (last_activity(S) < timeout_threshold) ∧ valid_token(S)
```

### Property 5: MCP Security
**Validates: Requirements 4.2**
```
For all MCP requests M:
  process(M) ⟹ valid_api_key(M) ∧ within_rate_limit(M) ∧ authorized_operation(M)
```

## Testing Strategy

### Unit Tests
- Authentication middleware
- Authorization logic
- Data access layer
- MCP endpoint handlers

### Integration Tests
- End-to-end user flows
- Cross-service communication
- Database connectivity
- External API integration

### Security Tests
- Penetration testing
- Vulnerability scanning
- Authentication bypass attempts
- Authorization escalation tests

### Performance Tests
- Load testing (1000 concurrent users)
- Stress testing (peak capacity)
- BigQuery query performance
- Cache effectiveness

### Property-Based Tests
- Authentication property validation
- Authorization consistency checks
- Session management verification
- Data security compliance
- MCP security validation

## Migration Plan

### Phase 1: Infrastructure Setup (Week 1-2)
- Deploy AWS infrastructure
- Configure networking and security
- Set up monitoring and logging

### Phase 2: Application Migration (Week 3-4)
- Containerize application
- Deploy to ECS
- Configure authentication

### Phase 3: Data Integration (Week 5-6)
- Set up BigQuery connectivity
- Implement caching layer
- Performance testing

### Phase 4: Security & MCP (Week 7-8)
- Security hardening
- MCP implementation
- Final testing and go-live

This design provides a comprehensive, secure, and scalable AWS deployment for the COMPASS application with all requested enterprise features.