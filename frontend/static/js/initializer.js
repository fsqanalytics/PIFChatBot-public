// Entry point and event bindings

import {
    user_input, toggle_side_bar, handle_input_box, handle_enter_key,
    send_btn, toggle_button, chat_input_container, tools_btn,
    print_pdf_button, reset_chat_button, append_message,
    setup_workflow_checkboxes
} from './dom.js';

import {
    gb_states, csm_variables, pif_entities, globals,
} from './globals.js';

import { send_message } from './open_chatbot.js';

document.addEventListener("DOMContentLoaded", () => {

    // Event listeners
    send_btn.addEventListener("click", send_message);
    user_input.addEventListener("keypress", handle_enter_key);
    user_input.addEventListener("input", handle_input_box);
    toggle_button.addEventListener('click', toggle_side_bar);
    print_pdf_button.addEventListener('click', function () { window.print(); })
    reset_chat_button.addEventListener('click', function () {
        // Reset chat state
        Object.assign(csm_variables, {
            current_state: null,
            last_user_message: null,
            next_state: null,
            waiting_for_bot_response: false,
            last_message_from_bot: false,
            bot_pause_message: null,
        });
        // Reset open chat variables
        Object.assign(pif_entities, {
            pathogen: null,
            agent: null,
            food_category: null,
            food_subcategory: null,
            food_class: null,
            food_subclass: null,
            sampling_stage: null,
            country: null,
            temperature_retail: null,
            rte_status: null,
            organ_of_sampling: null
        });
        // Reset chat history, report texts, images, and tables
        globals.report_texts = {};
        globals.report_images = [];
        globals.report_plot_data = {};
        globals.report_tables = [];
        // Reset applicable variables
        globals.applicable_variables = null;
        globals.applicable_variable = null;
        globals.chosen_meta_analysis_variables = [];
        globals.is_able_to_perform_another_meta_analysis = true;
        // Reset dataset, and descriptive_stats
        globals.dataset = null;
        globals.descriptive_stats = null;
        // Clear chat box and reinitialize chat
        const chatBox = document.querySelector('.chat-box');
        if (chatBox) {
            chatBox.innerHTML = '';
            initialize_chat();
            chatBox.scrollTop = 0;
        }
        // Hide chat input container and tools button
        chat_input_container.hidden = true;
        tools_btn.style.display = 'none';
    });

    function initialize_chat() {
        append_message(
            `<div>
                <strong>Welcome to the PIF Database Assistant!</strong><br><br>
                I'm your interactive guide to exploring the <i>Pathogens in Foods Database</i> - helping
                you:<br><br>
                <strong>Search</strong> 13,100+ pathogen records
                (bacteria, viruses, parasites)<br>
                <strong>Analyze</strong> data with meta-analysis
                tools<br>
                <strong>Generate</strong> dynamic reports and
                visualizations<br><br>
            </div>`
            , 'bot', true);
        append_message(
            `<div>
                I can assist you with two main workflows. Please select the one that best fits your needs:

                <div class="workflow-options">
                    <label class="workflow-option">
                        <input type="checkbox" name="workflow" value="guided_bot">
                        <span class="checkbox-custom"></span>
                        <strong>Guided Meta-Analysis and Reporting</strong>
                        <span>(on specific pathogens and foods)</span>
                    </label>
                    <label class="workflow-option">
                        <input type="checkbox" name="workflow" value="open_chat">
                        <span class="checkbox-custom"></span>
                        <strong>Explore the PIF Database</strong>
                        <span>(using open chat)</span>
                    </label>
                </div>
            </div>`
            , 'bot', true);
        setup_workflow_checkboxes();
    }

    initialize_chat();

});