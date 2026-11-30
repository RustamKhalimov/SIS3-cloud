# SIS 3 — Order Processing System

## Project Overview

This project implements an event-driven Order Processing REST API using AWS services and Infrastructure as Code.

The infrastructure is deployed using AWS CloudFormation.

## Architecture

The application consists of two ECS Fargate services:

- **API Service** — receives HTTP requests and publishes OrderCreated events to SNS.
- **Worker Service** — consumes messages from SQS and stores processed event IDs in DynamoDB.

Event flow:

API → SNS → SQS → ECS Worker → DynamoDB

Failed messages are automatically moved to a Dead-Letter Queue (DLQ) after the configured number of unsuccessful deliveries.

## AWS Services

- Amazon ECS Fargate
- Amazon ECR
- Amazon SNS
- Amazon SQS
- Amazon DynamoDB
- AWS CloudFormation
- Application Load Balancer
- Amazon CloudWatch
- AWS X-Ray
- AWS IAM

## API Endpoints

| Method | Endpoint | Description |
|---|---|---|
| GET | / | API information |
| GET | /health | Health check |
| POST | /orders | Create an order and publish an event |

Example POST request:

```json
{
  "orderId": "order-001",
  "customerName": "Rustam",
  "amount": 1500
}
```

## Practice 8 — Monitoring and Observability

### 1. Custom CloudWatch Metrics

A custom CloudWatch namespace was created:

`SIS3/CustomMetrics`

The application publishes the following metrics:

- `OrdersCreated` — number of created orders.
- `EventsProcessed` — number of events processed by the worker.

The metrics use the `Service` dimension and are published using the AWS CloudWatch SDK.

### 2. Structured Logs and Logs Insights

Application logs are stored in the CloudWatch Log Group:

`/ecs/sis3-foundation`

Log retention is configured for 14 days.

A saved CloudWatch Logs Insights query named `Errors by Type` was created to analyze application errors.

### 3. CloudWatch Alarm and SNS Notifications

The CloudWatch alarm `SIS3-DLQ-Message-Alarm` monitors the number of visible messages in the Dead-Letter Queue.

- Metric: `ApproximateNumberOfMessagesVisible`
- Namespace: `AWS/SQS`
- Threshold: 1 message
- Evaluation period: 1 minute

When the DLQ contains at least one visible message, the alarm changes to `ALARM` and sends a notification through the SNS topic:

`sis3-cloudwatch-alerts`

The alarm was tested by sending a test message to the DLQ. After the message was removed, the alarm returned to `OK`.

### 4. CloudWatch Dashboard

A CloudWatch dashboard named `SIS3-Observability` was created.

It includes widgets for:

- Traffic
- Errors
- Latency
- Saturation (CPU and memory)
- Custom application metrics
- DLQ alarm status

The dashboard configuration is exported and stored in:

`monitoring/dashboard.json`

### 5. AWS X-Ray Distributed Tracing

AWS X-Ray tracing was integrated using the OpenTelemetry SDK and AWS Distro for OpenTelemetry (ADOT) Collector.

A test `POST /orders` request was traced successfully.

The trace included:
- `orders-api` service
- HTTP `POST /orders` request
- SNS `Publish` operation
- CloudWatch `PutMetricData` operation

The trace was verified in the AWS X-Ray Trace Map.

### 6. AWS Budget Alerts

A monthly AWS Cost Budget named `Monthly-Budget` was created.

- Budget amount: $10 per month
- Actual cost alert: 50%
- Actual cost alert: 100%

Email notifications are configured for both thresholds.

## Monitoring and Observability Files

- `monitoring/dashboard.json` — exported CloudWatch dashboard configuration.
- `src/tracing.js` — OpenTelemetry tracing initialization.

## Infrastructure Deployment

AWS infrastructure is managed using CloudFormation templates located in the `infra/` directory.

- `infra/foundation.yaml`
- `infra/app.yaml`
