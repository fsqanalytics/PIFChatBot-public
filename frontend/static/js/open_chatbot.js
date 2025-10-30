

import { handle_api_call } from './api.js';
import { API_ENDPOINTS, oc_states, csm_variables, pif_entities, globals } from './globals.js';
import { chat_input_container, append_message, user_input, char_counter, send_btn, start_typing_animation, tools_btn } from './dom.js';
import { format_entity_data } from './helpers.js';
import { update_chat_state } from './state.js';
import { show_image } from './renderers.js';

// Function to handle different states of the open chat
export async function open_chat_states() {
    let typing_message = null;
    switch (csm_variables.current_state) {
        case oc_states.INIT:
            // Show chat input container
            chat_input_container.hidden = false;
            // Show tools button
            tools_btn.style.display = 'block';
            // Welcome message
            append_message(`
                <p>All right! Let's explore the PIF database together.</p>
                
                <div style="background: #f4f8f4; border: 1px solid #d4e5d4; border-radius: 8px; padding: 20px; font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif; line-height: 1.6; color: #333;">
                    <div style="display: flex; align-items: center; border-bottom: 2px solid #c8e6c9; padding-bottom: 12px; margin-bottom: 16px;">
                        <h3 style="margin: 0; color: #2e7d32; font-size: 18px;">Getting Started: Quick Guide</h3>
                    </div>
                    <div style="margin-bottom: 24px;">
                        <p>The open chat module supports natural, plain English questions using a <strong>small language model with function calling</strong> capabilities. This means you can simply type your query without needing to know any specific syntax.</p>

                        <p><strong>Important:</strong> The system is currently <strong>under development</strong>, so it can only respond to a limited range of questions based on the tools available in its current toolbox.</p>

                        <p>Here are a few examples of the types of questions you can ask:</p>
                        <ul style="list-style-type: none; padding-left: 0; margin-top: 8px;">
                            <li style="background: #e8f5e9; padding: 6px 10px; border-radius: 4px; margin-bottom: 6px; font-family: 'Courier New', Courier, monospace;">Show me data on Salmonella in Portugal</li>
                            <li style="background: #e8f5e9; padding: 6px 10px; border-radius: 4px; margin-bottom: 6px; font-family: 'Courier New', Courier, monospace;">What is the prevalence of Listeria in dairy products in Spain?</li>
                            <li style="background: #e8f5e9; padding: 6px 10px; border-radius: 4px; margin-bottom: 6px; font-family: 'Courier New', Courier, monospace;">How has the prevalence of Salmonella in poultry changed over the years?</li>
                        </ul>

                        <div style="background: #e8f5e9; border-left: 4px solid #81c784; border-radius: 4px; padding: 10px 16px; margin-bottom: 18px;">
                            <strong>Entity Extraction:</strong> The bot automatically identifies key entities in your question - such as pathogen, food item, country, sampling stage, and more - to form precise queries and fetch relevant data. This enables you to ask anything from simple to very specific questions.
                        </div>

                        <p style="margin-top: 16px;">For further assistance, click on the <strong>top-right tools icon</strong> <i class="fas fa-tools"></i>.</p>
                    </div>
                </div>


                <div style="background: #fff3e0; border-left: 4px solid #ff9800; padding: 12px 16px; margin: 16px 0; border-radius: 4px;">
                    <p><strong>Important Note:</strong></p>
                    <p>Please be <strong>specific</strong> in your questions to get the best answers.</p>
                    <p>After asking a question, you'll be presented with the matched PIF database schema. 
                    If the matched schema doesn't fit your question, consider writing a more precise 
                    question that takes into account the PIF database structure.</p>
                </div>

                <p>To get started, type your message in the chat box below.</p>
            `, 'bot', true);
            update_chat_state({ 'current_state': oc_states.IDLE, 'waiting_for_bot_response': false, 'last_message_from_bot': true });
            break;
        case oc_states.IDLE:
            update_input_box_state();
            break;
        case oc_states.ANSWER_USER_QUESTION:
            let data = {
                endpoint: API_ENDPOINTS.PY_ANSWER_USER_QUESTION,
                payload: {
                    question: csm_variables.last_user_message,
                    dataset: globals.dataset || [],
                    collection_name: pif_entities.pathogen || null
                }
            }
            typing_message = append_message(`<span class="typing-dots">Analysing</span>`, "bot", true);
            start_typing_animation(typing_message.querySelector(".typing-dots"), "Analysing");
            await handle_api_call(data).then(response => {
                clearInterval(typing_message.querySelector(".typing-dots")._typingInterval);
                typing_message.remove();
                if (response) {
                    console.log("ANSWER USER QUESTION:", response);
                    if (response.tool_call.name == "dataset_load") {
                        globals.dataset = response.tool_output.dataset;
                        update_oc_variables(response);
                        let formatted_entities = format_entity_data(response.tool_output.matched_entities);
                        append_message(formatted_entities, "bot", true);
                        append_message(response.tool_output.message, "bot", true);
                    } else if (response.tool_call.name == "trend_analysis") {
                        if (response.tool_output.data.plot_base64 !== null) {
                            globals.dataset = response.tool_output.dataset;
                            update_oc_variables(response);
                            let formatted_entities = format_entity_data(response.tool_output.matched_entities);
                            append_message(formatted_entities, "bot", true);
                            show_image(response.tool_output.data.plot_base64, "Trend analysis of prevalence over years");
                        } else {
                            append_message("No plot available for trend analysis.", "bot", true);
                        }
                        append_message(response.tool_output.message, "bot", true);
                    } else {
                        // General question answered
                        // Check if matched entities are present and update pif_entities
                        if (response.tool_output.matched_entities) {
                            globals.dataset = response.tool_output.dataset;
                            update_oc_variables(response);
                            let formatted_entities = format_entity_data(response.tool_output.matched_entities);
                            append_message(formatted_entities, "bot", true);
                        }
                        append_message(response.tool_output.message, "bot", true);
                    }
                } else {
                    append_message("?? Unable to answer your question. Please try again.", "bot", true);
                }
                update_chat_state({ 'current_state': oc_states.IDLE, 'waiting_for_bot_response': false, 'last_message_from_bot': true });
                open_chat_states();
            });
            break;
    }
}

// Function to send user message
export function send_message() {
    const message = user_input.value.trim();

    if (message && !csm_variables.waiting_for_bot_response && csm_variables.last_message_from_bot) {
        csm_variables.last_user_message = message;
        append_message(message, "user");
        // Reset input box and character counter
        char_counter.textContent = "0/150";
        user_input.value = "";
        update_chat_state({ 'current_state': oc_states.ANSWER_USER_QUESTION, 'waiting_for_bot_response': true, 'last_message_from_bot': false });
        update_input_box_state();
        open_chat_states();
    }
}

// Function to initialize open chat
export function initialize_open_chat() {
    update_chat_state({ 'current_state': oc_states.INIT, 'last_message_from_bot': true });
    open_chat_states();
}

// Function to update input box and send button state
function update_input_box_state() {
    const userCanSendMessage = !csm_variables.waiting_for_bot_response
        && csm_variables.last_message_from_bot;

    send_btn.disabled = !userCanSendMessage;
    user_input.disabled = !userCanSendMessage;

    if (!userCanSendMessage) {
        if (csm_variables.waiting_for_bot_response) {
            user_input.placeholder = "Wait for bot response ...";
        }
    } else {
        user_input.placeholder = "Ask PIF";
    }
}

// Function to update open chat extracted entities variables
function update_oc_variables(response) {
    Object.assign(pif_entities, {
        pathogen: response.tool_output.matched_entities.Pathogen || null,
        agent: response.tool_output.matched_entities.Agent || null,
        food_category: response.tool_output.matched_entities.Category || null,
        food_subcategory: response.tool_output.matched_entities.SubCategory || null,
        food_class: response.tool_output.matched_entities.FoodClass || null,
        food_subclass: response.tool_output.matched_entities.FoodSubClass || null,
        sampling_stage: response.tool_output.matched_entities.SamplingStage || null,
        country: response.tool_output.matched_entities.CountrySampling || null,
        temperature_retail: response.tool_output.matched_entities.TemperatureRetail || null,
        rte_status: response.tool_output.matched_entities.RTE || null,
        organ_of_sampling: response.tool_output.matched_entities.OrganSampled || null,
    });
}