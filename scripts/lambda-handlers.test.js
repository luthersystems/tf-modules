'use strict';

// Runs the Node.js Lambdas of these modules the way the Lambda runtime does,
// on the Node.js version that runs this file (test-lambdas in main.yml).
//
// Why this exists: terraform validate never runs the functions, and Node.js 24
// removed callback handlers from the runtime. With only the runtime changed,
// the Slack alert functions would have deployed cleanly and then sent nothing.
//
// Secrets Manager, SNS and Slack are fakes, so a pass does not cover the AWS SDK
// that the Lambda runtime bundles.
//
// Run: node --test scripts/lambda-handlers.test.js

const test = require('node:test');
const assert = require('node:assert/strict');
const { EventEmitter } = require('node:events');
const fs = require('node:fs');
const https = require('node:https');
const Module = require('node:module');
const path = require('node:path');
const { inspect } = require('node:util');
const zlib = require('node:zlib');

const root = path.join(__dirname, '..');
const WEBHOOK = 'https://hooks.slack.test/services/T/B/x?y=1';

// What the fakes do in the current test, and the requests Slack got.
let secret, slack, sent, publish, published;

class SecretsManager {
    async getSecretValue({ SecretId }) {
        assert.equal(SecretId, 'secret-arn');
        return secret();
    }
}

class SNS {
    constructor({ region }) {
        this.region = region;
    }
    async publish(input) {
        publish();
        published.push({ region: this.region, ...input });
    }
}

const load = Module._load;
Module._load = function (request, ...rest) {
    if (request === '@aws-sdk/client-secrets-manager') return { SecretsManager };
    if (request === '@aws-sdk/client-sns') return { SNS };
    return load.call(this, request, ...rest);
};

https.request = (url, options, onResponse) => {
    const req = new EventEmitter();
    req.end = (body) => {
        sent.push({ url: String(url), options, body });
        setImmediate(() => {
            if (slack instanceof Error) return req.emit('error', slack);
            const res = new EventEmitter();
            res.setEncoding = () => {};
            res.statusCode = slack;
            res.statusMessage = 'status';
            onResponse(res);
            res.emit('data', 'ok');
            res.emit('end');
        });
    };
    return req;
};

for (const f of ['log', 'info', 'error']) console[f] = () => {};

function loadHandler(module, env = {}) {
    Object.assign(process.env, {
        chatbotTopicArn: '', slackChannel: 'alerts', webHookUrlSecretId: 'secret-arn', webHookUrlSecretRegion: 'us-west-2', ...env,
    });
    const file = path.join(root, module, 'files/index.js');
    delete require.cache[file];
    return require(file).handler;
}

test.beforeEach(() => {
    secret = () => ({ SecretString: WEBHOOK });
    slack = 200;
    sent = [];
    publish = () => {};
    published = [];
});

const snsEvent = { Records: [{ Sns: { Subject: 'subject', Message: 'disk full: é' } }] };
const logsEvent = (message) => ({
    awslogs: {
        data: zlib.gzipSync(JSON.stringify({
            logGroup: 'group', logStream: 'stream', logEvents: [{ message, timestamp: 0 }],
        })).toString('base64'),
    },
});

const modules = [
    ['aws-lambda-sns-slack-alerts', snsEvent],
    ['aws-lambda-cloudwatch-logs-slack-alerts', logsEvent('fatal: disk full')],
];

for (const [module, event] of modules) {
    test(`${module}: is not a callback handler`, () => {
        // From Node.js 24 the runtime passes only event and context.
        assert.ok(loadHandler(module).length < 3);
    });

    test(`${module}: posts to Slack before it returns`, async () => {
        await loadHandler(module)(event, {});
        assert.equal(sent.length, 1);
        assert.equal(sent[0].url, WEBHOOK);
        assert.equal(sent[0].options.method, 'POST');
        assert.equal(sent[0].options.headers['Content-Length'], Buffer.byteLength(sent[0].body));
        assert.equal(JSON.parse(sent[0].body).channel, 'alerts');
        assert.match(JSON.parse(sent[0].body).attachments[0].text, /disk full/);
    });

    test(`${module}: fails, so Lambda retries, when the alert may not have arrived`, async () => {
        slack = 500;
        await assert.rejects(loadHandler(module)(event, {}), /Server error/);
        slack = new Error('ECONNRESET');
        await assert.rejects(loadHandler(module)(event, {}), /ECONNRESET/);
        secret = () => { throw new Error('AccessDenied'); };
        await assert.rejects(loadHandler(module)(event, {}), /AccessDenied/);
    });

    test(`${module}: keeps a malformed webhook secret out of its error`, async () => {
        secret = () => ({ SecretString: 'hooks.slack.test/services/T/B/token' });
        await assert.rejects(loadHandler(module)(event, {}), (err) => {
            assert.match(err.message, /not a valid URL/);
            assert.doesNotMatch(inspect(err, { showHidden: true }), /token/);
            return true;
        });
        assert.equal(sent.length, 0);
    });

    test(`${module}: does not retry a request that Slack rejects`, async () => {
        slack = 404;
        await loadHandler(module)(event, {});
        assert.equal(sent.length, 1);
    });
}

const chatbot = { chatbotTopicArn: 'arn:aws:sns:us-east-1:123456789012:alerts' };

test('aws-lambda-sns-slack-alerts: publishes for Chatbot and uses no webhook', async () => {
    secret = () => { throw new Error('must not read a secret'); };
    await loadHandler('aws-lambda-sns-slack-alerts', chatbot)(snsEvent, {});
    assert.equal(sent.length, 0);
    assert.equal(published.length, 1);
    assert.equal(published[0].TopicArn, chatbot.chatbotTopicArn);
    assert.equal(published[0].region, 'us-east-1');
    assert.deepEqual(JSON.parse(published[0].Message), {
        version: '1.0',
        source: 'custom',
        content: { textType: 'client-markdown', title: 'subject', description: 'disk full: é' },
    });
});

test('aws-lambda-sns-slack-alerts: cuts what Chatbot would drop as too long', async () => {
    const event = { Records: [{ Sns: { Subject: 's'.repeat(300), Message: 'm'.repeat(9000) } }] };
    await loadHandler('aws-lambda-sns-slack-alerts', chatbot)(event, {});
    const { content } = JSON.parse(published[0].Message);
    assert.ok(content.title.length <= 250);
    assert.ok(content.description.length <= 8000);
});

test('aws-lambda-sns-slack-alerts: fails, so Lambda retries, when the publish fails', async () => {
    publish = () => { throw new Error('AuthorizationError'); };
    await assert.rejects(loadHandler('aws-lambda-sns-slack-alerts', chatbot)(snsEvent, {}), /AuthorizationError/);
});

test('aws-lambda-cloudwatch-logs-slack-alerts: ignores events below the minimum severity', async () => {
    const handler = loadHandler('aws-lambda-cloudwatch-logs-slack-alerts', { minSeverityLevel: 'MED' });
    await handler(logsEvent('all good'), {});
    assert.equal(sent.length, 0);
    await handler(logsEvent('warning: disk'), {});
    assert.equal(sent.length, 1);
});

test('aws-lambda-cloudwatch-logs-slack-alerts: drops an event that is not gzip', async () => {
    await loadHandler('aws-lambda-cloudwatch-logs-slack-alerts')({ awslogs: { data: 'AAAA' } }, {});
    assert.equal(sent.length, 0);
});

test('aws-cf-reverse-proxy: redirects to the same path and query', async () => {
    const source = fs.readFileSync(path.join(root, 'aws-cf-reverse-proxy/src/index.js.tpl'), 'utf8')
        .replace('${REDIRECT_URL}', 'https://origin.test')
        .replace('${REDIRECT_HTTP_CODE}', '302');
    const m = new Module('edge');
    m._compile(source, 'edge.js');
    assert.ok(m.exports.handler.length < 3);
    const res = await m.exports.handler({ Records: [{ cf: { request: { uri: '/a', querystring: 'b=c' } } }] }, {});
    assert.equal(res.status, '302');
    assert.equal(res.headers.location[0].value, 'https://origin.test/a?b=c');
});
