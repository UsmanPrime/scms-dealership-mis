'use strict';

const https = require('node:https');

const cipher = 'PSK-AES256-GCM-SHA384';
const identity = 'scms-issuer';
const tls = { minVersion: 'TLSv1.2', maxVersion: 'TLSv1.2', ciphers: cipher };

function serverOptions(key) {
    const psk = Buffer.from(key, 'hex');
    return { ...tls, pskCallback: (_socket, peer) => peer === identity ? psk : null };
}

function callWorker({ key, port }, operation, signal) {
    const psk = Buffer.from(key, 'hex');
    const body = JSON.stringify(operation);
    const deadline = AbortSignal.timeout(35000);
    return new Promise((resolve, reject) => {
        const request = https.request({
            ...tls, hostname: '127.0.0.1', port, method: 'POST', path: '/operation', agent: false,
            // This connection authenticates with the sole enabled PSK cipher without certificates.
            rejectUnauthorized: false,
            pskCallback: () => ({ psk, identity }),
            signal: signal ? AbortSignal.any([signal, deadline]) : deadline,
            headers: { 'Content-Type': 'application/json', 'Content-Length': Buffer.byteLength(body) }
        }, async response => {
            try {
                const chunks = [];
                for await (const chunk of response) chunks.push(chunk);
                resolve({ status: response.statusCode, ...JSON.parse(Buffer.concat(chunks)) });
            } catch (error) {
                reject(error);
            }
        });
        request.on('error', reject);
        request.end(body);
    });
}

module.exports = { serverOptions, callWorker };
