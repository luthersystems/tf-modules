'use strict';

const { SecretsManager } = require('@aws-sdk/client-secrets-manager');
const { SNS } = require('@aws-sdk/client-sns');
const https = require('https');

// When set, AWS Chatbot posts the alert and there is no webhook.
const chatbotTopicArn = process.env['chatbotTopicArn'];
const slackChannel = process.env['slackChannel'];
const webHookUrlSecretId = process.env['webHookUrlSecretId'];
const secretsManagerRegion = process.env['webHookUrlSecretRegion'];
const secretsManager = new SecretsManager({
    region: secretsManagerRegion
});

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

// Publishes the alert for AWS Chatbot to post. Chatbot posts nothing for plain
// text, only its custom notification format, and it drops one that is over its
// length limits (250 for the title, 8000 for the description) without an error
// here. So cut a long alert: part of it is better than none of it.
async function publishToChatbot(subject, message) {
    const content = {
        textType: 'client-markdown',
        description: message.slice(0, 7900)
    };
    if (subject) {
        content.title = subject.slice(0, 250);
    }
    // The topic can be in another region than the Lambda.
    const sns = new SNS({ region: chatbotTopicArn.split(':')[3] });
    await sns.publish({
        TopicArn: chatbotTopicArn,
        Message: JSON.stringify({ version: '1.0', source: 'custom', content })
    });
    console.info('Alert published for Chatbot');
}

async function processEvent(subject, message) {
    const attachment = [{
        "text": message
    }];

    const slackMessage = {
        channel: slackChannel,
        text: subject,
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

// async, not a callback: the Lambda runtime does not support callback handlers
// from Node.js 24 on.
exports.handler = async (event) => {
    console.log('Received event:', JSON.stringify(event, null, 4));
    const record = event.Records[0].Sns;
    if (chatbotTopicArn) {
        await publishToChatbot(record.Subject, record.Message);
    } else {
        await processEvent(record.Subject, record.Message);
    }
};
