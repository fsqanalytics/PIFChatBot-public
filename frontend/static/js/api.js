// API call handling

import { append_message } from './dom.js';

// api call waiting time
const controller = new AbortController();
const timeoutId = setTimeout(() => controller.abort(), 180000);

// Function to handle API calls with retries and error handlin
export async function handle_api_call(data, retries = 3) {
    if (!data.endpoint) {
        console.error("No endpoint specified for API call");
        return;
    }

    const requestOptions = {
        method: "POST",
        headers: {
            'Content-Type': 'application/json',
            'Accept': 'application/json,application/pdf',
        },
        body: JSON.stringify(data.payload || {}),
        signal: controller.signal
    };

    for (let attempt = 1; attempt <= retries; attempt++) {
        try {
            clearTimeout(timeoutId);
            const response = await fetch(data.endpoint, requestOptions);
            if (!response.ok) {
                throw new Error(`HTTP error! status: ${response.status}`);
            }

            const contentType = response.headers.get("content-type") || "";
            if (contentType.includes("application/pdf")) {
                // Return blob for PDF
                return await response.blob();
            } else {
                // Default: assume JSON
                return await response.json();
            }
        } catch (error) {
            console.error(`API call error (attempt ${attempt}):`, error);
            if (attempt === retries) {
                append_message("API call failed after multiple attempts. Please try again.", "bot", true);
                return;
            }
            await new Promise(res => setTimeout(res, 500));
        }
    }
}