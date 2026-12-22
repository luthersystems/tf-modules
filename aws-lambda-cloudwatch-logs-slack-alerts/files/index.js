'use strict';

const { SecretsManager } = require('@aws-sdk/client-secrets-manager');
const https = require('https');
const zlib = require('zlib');

const slackChannel = process.env['slackChannel'];
const minSeverityLevel = process.env['minSeverityLevel']; // LOW, MED
const webHookUrlSecretId = process.env['webHookUrlSecretId'];
const secretsManagerRegion = process.env['webHookUrlSecretRegion'];
const secretsManager = new SecretsManager({
    region: secretsManagerRegion
});

// These words in a log entry will trigger a red color in Slack
const DANGER_MESSAGES = ["error", "exception", "fatal"];

// These words in a log entry will trigger a yellow color in Slack
const WARNING_MESSAGES = ["warn"];


// Resolves with Slack's response. Rejects when the webhook URL cannot be read
// or Slack cannot be reached, so the invocation fails and Lambda retries it.
async function postMessage(message) {
    const body = JSON.stringify(message);
    let webHookUrl;
    try {
        const data = await secretsManager.getSecretValue({SecretId: webHookUrlSecretId});
        webHookUrl = data.SecretString;
    } catch (err) {
        console.error("Error retrieving secret", err);
        throw err;
    }
    // new URL's own error holds the whole string, and the Lambda runtime logs
    // an error's properties, so it would put the webhook token in the logs.
    if (!URL.canParse(webHookUrl)) {
        throw new Error('The Slack webhook secret is not a valid URL');
    }

    return new Promise((resolve, reject) => {
        const postReq = https.request(new URL(webHookUrl), {
            method: 'POST',
            headers: {
                'Content-Type': 'application/json',
                'Content-Length': Buffer.byteLength(body)
            }
        }, (res) => {
            const chunks = [];
            res.setEncoding('utf8');
            res.on('data', (chunk) => chunks.push(chunk));
            res.on('error', reject);
            res.on('end', () => resolve({
                body: chunks.join(''),
                statusCode: res.statusCode,
                statusMessage: res.statusMessage
            }));
        });
        postReq.on('error', reject);
        postReq.end(body);
    });
}

function getSeverityLevel(message) {
    const lowerMessage = message.toLowerCase();
    let severity = "Low";
    for (let dangerMessagesItem of DANGER_MESSAGES) {
        if (lowerMessage.indexOf(dangerMessagesItem) != -1) {
            severity = "High";
            break;
        }
    }
    if (severity == "Low") {
        for (let warningMessagesItem of WARNING_MESSAGES) {
            if (lowerMessage.indexOf(warningMessagesItem) != -1) {
                severity = "Medium";
                break;
            }
        }
    }
    return severity;
}

async function processEvents(events) {
    console.log(JSON.stringify(events));

    const messages = events.map( (e) => e.message).join('\n');
    const logGroup = events[0] && events[0].logGroupName || 'Missing logGroup';
    const logStream = events[0] && events[0].logStreamName || 'Missing logStream';

    let color = '#7CD197';
    let severity = getSeverityLevel(messages);

    if (severity == "Low") {
        if (minSeverityLevel !== 'LOW') {
            console.info("Ignoring low severity event");
            return;
        }
    } else if (severity == "Medium") {
        if (minSeverityLevel !== 'MED') {
            console.info("ignoring medium severity event");
            return;
        }
        color = '#e2d43b';
    } else {
        color = '#ad0614';
    }

    const attachment = [{
        "text": `${messages}`,
        "fields": [
            {"title": "Severity","value": `${severity}`, "short": true}
        ],
        "color": color
    }];

    const slackMessage = {
        channel: slackChannel,
        text: '*' + logGroup + '* - ' + logStream,
        attachments : attachment
    };

    const response = await postMessage(slackMessage);
    if (response.statusCode < 400) {
        console.info('Message posted successfully');
    } else if (response.statusCode < 500) {
        // Not thrown: a retry of a request that Slack rejects fails again.
        console.error(`Error posting message to Slack API: ${response.statusCode} - ${response.statusMessage}`);
    } else {
        throw new Error(`Server error when processing message: ${response.statusCode} - ${response.statusMessage}`);
    }
}

function parseEvent(logEvent, logGroupName, logStreamName) {
    return {
        message: logEvent.message,
        logGroupName: logGroupName,
        logStreamName: logStreamName,
        timestamp: new Date(logEvent.timestamp).toISOString()
    };
}

// async, not a callback: the Lambda runtime does not support callback handlers
// from Node.js 24 on.
exports.handler = async (event) => {
    const payload = Buffer.from(event.awslogs.data, 'base64');
    let result;
    try {
        result = zlib.gunzipSync(payload);
    } catch (error) {
        console.error("Error unzipping event", error);
        return;
    }
    const resultParsed = JSON.parse(result.toString('ascii'));
    const parsedEvents = resultParsed.logEvents.map( (logEvent) =>
        parseEvent(logEvent, resultParsed.logGroup, resultParsed.logStream)
    );
    await processEvents(parsedEvents);
};
