
const {
    CloudWatchClient,
    PutMetricDataCommand
} = require("@aws-sdk/client-cloudwatch");

const cloudWatch = new CloudWatchClient({
    region: process.env.AWS_REGION || "eu-central-1"
});

const NAMESPACE = "SIS3/CustomMetrics";

async function publishMetric(metricName, value, service) {
    try {
        await cloudWatch.send(
            new PutMetricDataCommand({
                Namespace: NAMESPACE,
                MetricData: [
                    {
                        MetricName: metricName,
                        Value: value,
                        Unit: "Count",
                        Timestamp: new Date(),
                        Dimensions: [
                            {
                                Name: "Service",
                                Value: service
                            }
                        ]
                    }
                ]
            })
        );

        console.log(
            `Metric published: ${metricName} = ${value}`
        );

    } catch (error) {
        console.error("CloudWatch metric error:", error);
    }
}

module.exports = { publishMetric };
