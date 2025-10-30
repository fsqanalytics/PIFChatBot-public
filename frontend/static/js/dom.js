// DOM element references and UI helpers

import { initialize_guided_bot } from './guided_bot.js';
import { initialize_open_chat, send_message } from './open_chatbot.js';

export const chat_box = document.getElementById("chat-box");
export const user_input = document.getElementById("user-input");
export const chat_input_container = document.getElementById("chat-input-container");
export const char_counter = document.getElementById("char-counter");
export const send_btn = document.getElementById("send-btn");
export const sidebar = document.getElementById('sidebar');
export const toggle_button = document.getElementById('toggle-sidebar');
export const toggle_icon = toggle_button.querySelector('img');
export const print_pdf_button = document.getElementById('print-btn');
export const reset_chat_button = document.getElementById('reset-chat-btn');
export const tools_btn = document.getElementById('tools-btn');
const tools_modal = document.getElementById('tools-modal');
const tools_modal_close = document.getElementById('tools-modal-close');

// Open the tools modal when clicking the tools button
tools_btn.onclick = () => {
    tools_modal.style.display = 'block';
};

// Close modal when clicking the close button
tools_modal_close.onclick = () => {
    tools_modal.style.display = 'none';
};

// Close modal when clicking outside the content
window.onclick = function (event) {
    if (event.target === tools_modal) {
        tools_modal.style.display = "none";
    }
};

// Function to handle input box character count and limit
export function handle_input_box() {
    const counter = user_input.value.length;
    char_counter.textContent = `${counter}/150`;
    // prevent user from typing more than 150 characters
    if (counter > 150) {
        user_input.value = user_input.value.slice(0, 150);
        char_counter.textContent = "150/150";
    }
};

// Function to handle Enter key press for sending message
export function handle_enter_key(event) {
    if (event.key === "Enter") send_message();
}

// Function to toggle sidebar visibility
export function toggle_side_bar() {
    sidebar.classList.toggle('collapsed');
    toggle_icon.style.transform = sidebar.classList.contains('collapsed') ? 'rotate(0deg)' : 'rotate(180deg)';
}

// Function to append a message to the chat box
export function append_message(content, className, isBot = false) {
    const chat_box = document.getElementById('chat-box');
    const msgDiv = document.createElement("div");
    msgDiv.classList.add("message", className);

    if (isBot) {
        msgDiv.innerHTML = `
        <img src="/static/assets/bot_avatar.png" class="bot-avatar" alt="Bot Avatar">
        <div class="bot-text">${content}</div>`;
        msgDiv.classList.add("bot");
    } else {
        msgDiv.innerHTML = `<div class="user-text">${content}</div>`;
        msgDiv.classList.add("user");
    }

    chat_box.appendChild(msgDiv);
    return msgDiv;
}

// Function to start typing animation while waiting for bot response
export function start_typing_animation(element, text) {
    let dotCount = 0;
    const maxDots = 3;
    element._typingInterval = setInterval(() => {
        dotCount = (dotCount + 1) % (maxDots + 1);
        element.textContent = text + ".".repeat(dotCount);
    }, 500);
}

// Function to setup Meta-analysis applicable variables checkboxes
export function setup_applicable_variables_checkboxes() {
    // Return a new Promise. The `resolve` function is the key.
    return new Promise(resolve => {
        document.querySelectorAll('.applicable-variables-option input[type="checkbox"]').forEach(checkbox => {
            checkbox.addEventListener("change", function () {
                // Ignore if the checkbox is already disabled
                if (this.disabled) return;

                if (this.checked) {
                    // Uncheck all other options
                    document.querySelectorAll('.applicable-variables-option input[type="checkbox"]').forEach(cb => {
                        if (cb !== this) cb.checked = false;
                    });

                    // Disable all options after one is chosen
                    document.querySelectorAll('.applicable-variables-option input').forEach(cb => {
                        cb.disabled = true;
                        cb.parentElement.classList.add("disabled");
                    });

                    // When the user makes a choice, resolve the promise with the value.
                    // This sends the value back to your `await` call.
                    resolve(this.value);
                }
            });
        });
    });
}

// Function to setup workflow selection checkboxes (Open Chat vs Guided Bot)
export function setup_workflow_checkboxes() {
    document.querySelectorAll('.workflow-option input[type="checkbox"]').forEach(checkbox => {
        checkbox.addEventListener("change", function () {
            if (this.checked) {
                document.querySelectorAll('.workflow-option input[type="checkbox"]').forEach(cb => {
                    if (cb !== this) cb.checked = false;
                });

                if (this.value === "guided_bot") {
                    initialize_guided_bot();
                } else if (this.value === "open_chat") {
                    initialize_open_chat();
                }

                document.querySelectorAll('.workflow-option input').forEach(cb => {
                    cb.disabled = true;
                    cb.parentElement.classList.add("disabled");
                });
            }
        });
    });
}