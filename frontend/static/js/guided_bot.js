// Chatbot workflow logic

import { gb_states, API_ENDPOINTS, pif_entities, csm_variables, globals } from './globals.js';
import {
    append_message, start_typing_animation,
    setup_applicable_variables_checkboxes, chat_box
} from './dom.js';
import {
    lowercase_and_remove_spaces, handle_selected_subcategories, format_chosen_applicable_variable,
    prepare_applicable_meta_analysis_variables
} from './helpers.js';
import { show_tree, show_image, show_dynamic_table } from './renderers.js';
import { handle_api_call } from './api.js';
import { update_chat_state } from './state.js';

// Function to handle different states of the guided bot
async function guided_bot_states() {
    let data = null;
    let typing_message = null;

    switch (csm_variables.current_state) {
        case gb_states.CHAT_PAUSE:
            append_message(
                csm_variables.bot_pause_message +
                `<div class="chatbot-question-options">
                        <label class="chatbot-question-option">
                            <input type="checkbox" name="chat-pause" value="yes">
                            <span class="checkbox-custom"></span>
                            <span>Yes</span>
                        </label>
                            <label class="chatbot-question-option">
                            <input type="checkbox" name="chat-pause" value="no">
                            <span class="checkbox-custom"></span>
                            <span>No</span>
                        </label>
                    </div>`, "bot", true
            );
            setup_chat_pause_checkboxes();
            break;
        case gb_states.TREE.SELECT_PATHOGEN_TYPE:
            let tree_data = await fetch_pathogen_type_tree();
            append_message("Which type of pathogen are you interested in? <button id='submit-selection' class='send-selected-tree-btn' disabled>submit</button>", "bot", true);
            show_tree(tree_data, "single").then(selectedOption => {
                pif_entities.pathogen = selectedOption;
                update_chat_state({ 'current_state': gb_states.TREE.SELECT_AGENT });
                guided_bot_states();
            });
            break;
        case gb_states.TREE.SELECT_AGENT:
            let agent_tree_data = await fetch_agent_tree();
            append_message("Which agent are you interested in? <button id='submit-selection' class='send-selected-tree-btn' disabled>submit</button>", "bot", true);
            show_tree(agent_tree_data, "single").then(selectedOption => {
                pif_entities.agent = selectedOption;
                update_chat_state({ 'current_state': gb_states.TREE.SELECT_FOOD_CATEGORY });
                guided_bot_states();
            });
            break;
        case gb_states.TREE.SELECT_FOOD_CATEGORY:
            let food_category_tree_data = await fetch_food_category_tree();
            append_message("Which food category are you interested in? <button id='submit-selection' class='send-selected-tree-btn' disabled>submit</button>", "bot", true);
            show_tree(food_category_tree_data, "single").then(selectedOption => {
                pif_entities.food_category = selectedOption;
                update_chat_state({ 'current_state': gb_states.TREE.SELECT_FOOD_SUBCATEGORY });
                guided_bot_states();
            });
            break;
        case gb_states.TREE.SELECT_FOOD_SUBCATEGORY:
            let food_subcategory_tree_data = await fetch_food_subcategory_tree();

            let selectionMode = "multiple";
            // special case for category
            if (pif_entities.pathogen === "Bacteria" && (
                pif_entities.food_category === "Meat and meat products" ||
                pif_entities.food_category === "Milk and milk products (dairy)" ||
                pif_entities.food_category === "Composite dishes" ||
                pif_entities.food_category === "Aquatic based food"
            )
            ) {
                selectionMode = "single";
            }
            append_message("Which food subcategory are you interested in? <button id='submit-selection' class='send-selected-tree-btn' disabled>submit</button>", "bot", true);
            show_tree(food_subcategory_tree_data, selectionMode).then(selectedOptions => {
                pif_entities.food_subcategory = selectedOptions;
                update_chat_state({ 'current_state': gb_states.METADATA_ANALYSIS.INIT });
                guided_bot_states();
            });
            break;
        case gb_states.METADATA_ANALYSIS.INIT:
            handle_selected_subcategories();
            // iterate over workflow data and append to chat
            let workflowMessage = "The selected dataset consists of: <ul>";
            workflowMessage += `<li>Pathogen: ${pif_entities.pathogen}</li>`;
            workflowMessage += `<li>Agent: ${pif_entities.agent}</li>`;
            workflowMessage += `<li>Category: ${pif_entities.food_category}</li>`;
            workflowMessage += `<li>Subcategory: ${pif_entities.food_subcategory.join("; ")}</li>`;
            workflowMessage += "</ul>";
            append_message(workflowMessage, "bot", true);
            update_chat_state({ 'current_state': gb_states.METADATA_ANALYSIS.LOAD_DATASET });
            guided_bot_states();
            break;
        case gb_states.METADATA_ANALYSIS.LOAD_DATASET:
            data = {
                endpoint: API_ENDPOINTS.PY_LOAD_DATASET,
                payload: {
                    'query': {
                        'Agent': pif_entities.agent,
                        'Category': pif_entities.food_category,
                        'SubCategory': pif_entities.food_subcategory
                    },
                    'collection_name': pif_entities.pathogen
                }
            }
            typing_message = append_message(`<span class="typing-dots">Fetching dataset from database</span>`, "bot", true);
            start_typing_animation(typing_message.querySelector(".typing-dots"), "Fetching dataset from database");
            await handle_api_call(data).then(response => {
                clearInterval(typing_message.querySelector(".typing-dots")._typingInterval);
                typing_message.remove();
                // console.log("LOAD_DATASET response:", response);
                globals.dataset = response.results;
                update_chat_state({ 'current_state': gb_states.METADATA_ANALYSIS.DATA_PREP });
                guided_bot_states();
            });
            break;
        case gb_states.METADATA_ANALYSIS.DATA_PREP:
            data = {
                endpoint: API_ENDPOINTS.R_DATA_PREP,
                payload: {
                    dataset: globals.dataset,
                    pathogen: pif_entities.pathogen,
                }
            }
            typing_message = append_message(`<span class="typing-dots">Preparing data for analysis</span>`, "bot", true);
            start_typing_animation(typing_message.querySelector(".typing-dots"), "Preparing data for analysis");
            await handle_api_call(data).then(response => {
                clearInterval(typing_message.querySelector(".typing-dots")._typingInterval);
                typing_message.remove();
                // console.log("DATA_PREP response:", response);
                globals.dataset = response;
                update_chat_state({ 'current_state': gb_states.METADATA_ANALYSIS.DESCRIPTIVE_ANALYSIS });
                guided_bot_states();
            });
            break;
        case gb_states.METADATA_ANALYSIS.DESCRIPTIVE_ANALYSIS:
            data = {
                endpoint: API_ENDPOINTS.R_DESCRIPTIVE_STATS,
                payload: {
                    dataset: globals.dataset,
                    pathogen: pif_entities.pathogen,
                }
            }
            typing_message = append_message(`<span class="typing-dots">Analysing selected dataset</span>`, "bot", true);
            start_typing_animation(typing_message.querySelector(".typing-dots"), "Analysing selected dataset");
            await handle_api_call(data).then(response => {
                clearInterval(typing_message.querySelector(".typing-dots")._typingInterval);
                typing_message.remove();
                globals.descriptive_stats = response;
                // console.log("DESCRIPTIVE_ANALYSIS response:", response);
                update_chat_state({ 'current_state': gb_states.METADATA_ANALYSIS.DESCRIPTIVE_SUMMARY });
                guided_bot_states();
            });
            break;
        case gb_states.METADATA_ANALYSIS.DESCRIPTIVE_SUMMARY:
            data = {
                endpoint: API_ENDPOINTS.PY_DESCRIPTIVE_SUMMARY,
                payload: {
                    descriptive_stats: globals.descriptive_stats,
                    pathogen: pif_entities.pathogen,
                }
            }
            typing_message = append_message(`<span class="typing-dots">Analysing selected dataset</span>`, "bot", true);
            start_typing_animation(typing_message.querySelector(".typing-dots"), "Analysing selected dataset");
            await handle_api_call(data).then(response => {
                clearInterval(typing_message.querySelector(".typing-dots")._typingInterval);
                typing_message.remove();
                // console.log("DESCRIPTIVE_SUMMARY response:", response);
                globals.report_texts['dataset_summary'] = response.descriptive_summary;
                append_message(response.descriptive_summary, "bot", true);
                update_chat_state({ 'current_state': gb_states.METADATA_ANALYSIS.WORDCLOUD_FOOD_ANALYSIS });
                guided_bot_states();
            });
            break;
        case gb_states.METADATA_ANALYSIS.WORDCLOUD_FOOD_ANALYSIS:
            data = {
                endpoint: API_ENDPOINTS.R_WORDCLOUD_FOOD_STATS,
                payload: globals.dataset
            }
            typing_message = append_message(`<span class="typing-dots">Analysing</span>`, "bot", true);
            start_typing_animation(typing_message.querySelector(".typing-dots"), "Analysing");
            await handle_api_call(data).then(response => {
                clearInterval(typing_message.querySelector(".typing-dots")._typingInterval);
                typing_message.remove();
                // console.log("WORDCLOUD_FOOD_ANALYSIS response:", response);
                show_image(response.food_wordcloud, "Wordcloud of food type");
                update_chat_state({ 'current_state': gb_states.METADATA_ANALYSIS.WORDCLOUD_ANALYTICAL_METHODS_ANALYSIS });
                guided_bot_states();
            });
            break;
        case gb_states.METADATA_ANALYSIS.WORDCLOUD_ANALYTICAL_METHODS_ANALYSIS:
            data = {
                endpoint: API_ENDPOINTS.R_WORDCLOUD_ANALYTICAL_METHODS_STATS,
                payload: globals.dataset
            }
            typing_message = append_message(`<span class="typing-dots">Analysing</span>`, "bot", true);
            start_typing_animation(typing_message.querySelector(".typing-dots"), "Analysing");
            await handle_api_call(data).then(response => {
                clearInterval(typing_message.querySelector(".typing-dots")._typingInterval);
                typing_message.remove();
                // console.log("WORDCLOUD_ANALYTICAL_METHODS_ANALYSIS response:", response);
                show_image(response.analytical_methods_wordcloud, "Wordcloud of assay type");
                update_chat_state({ 'current_state': gb_states.CHAT_PAUSE, 'bot_pause_message': "Would you like to explore the food characteristics on pooled prevalences?", "next_state": gb_states.METADATA_ANALYSIS.POOLED_PREVALENCE_YEAR_ANALYSIS });
                guided_bot_states();
            });
            break;
        case gb_states.METADATA_ANALYSIS.POOLED_PREVALENCE_YEAR_ANALYSIS:
            data = {
                endpoint: API_ENDPOINTS.R_POOLED_PREVALENCE_YEAR_STATS,
                payload: globals.dataset
            }
            typing_message = append_message(`<span class="typing-dots">Analysing</span>`, "bot", true);
            start_typing_animation(typing_message.querySelector(".typing-dots"), "Analysing");
            await handle_api_call(data).then(response => {
                clearInterval(typing_message.querySelector(".typing-dots")._typingInterval);
                typing_message.remove();
                // console.log("POOLED_PREVALENCE_YEAR_ANALYSIS response:", response);
                if (typeof response.year_significance === "string" && response.year_significance.startsWith("Error:")) {
                    append_message("?? " + response.year_significance, "bot", true);
                } else {
                    globals.report_texts['pooled_prevalence_year_analysis'] = response.year_significance[0];
                    show_image(response.pool_prevalence_year, "Pooled prevalence analysis by year");
                    append_message(response.year_significance, "bot", true);
                }
                update_chat_state({ 'current_state': gb_states.METADATA_ANALYSIS.POOLED_PREVALENCE_SAMPLING_STAGE_ANALYSIS });
                guided_bot_states();
            });
            break;
        case gb_states.METADATA_ANALYSIS.POOLED_PREVALENCE_SAMPLING_STAGE_ANALYSIS:
            data = {
                endpoint: API_ENDPOINTS.R_POOLED_PREVALENCE_SAMPLING_STAGE_STATS,
                payload: globals.dataset
            }
            typing_message = append_message(`<span class="typing-dots">Analysing</span>`, "bot", true);
            start_typing_animation(typing_message.querySelector(".typing-dots"), "Analysing");
            await handle_api_call(data).then(response => {
                clearInterval(typing_message.querySelector(".typing-dots")._typingInterval);
                typing_message.remove();
                // console.log("POOLED_PREVALENCE_SAMPLING_STAGE_ANALYSIS response:", response);
                if (typeof response.predictions_na === "string" && response.predictions_na.startsWith("Error:")) {
                    append_message("?? " + response.predictions_na, "bot", true);
                } else {
                    globals.report_plot_data['pooled_prevalence_sampling_stage'] = response.plot_data;
                    // console.log("Pooled prevalence sampling stage data:", response.plot_data);
                    show_image(response.pool_prevalence_sampling_stage, "Pooled prevalence analysis by sampling stage");
                }
                update_chat_state({ 'current_state': gb_states.METADATA_ANALYSIS.POOLED_PREVALENCE_PACK_STATUS_ANALYSIS });
                guided_bot_states();
            });
            break;
        case gb_states.METADATA_ANALYSIS.POOLED_PREVALENCE_PACK_STATUS_ANALYSIS:
            data = {
                endpoint: API_ENDPOINTS.R_POOLED_PREVALENCE_PACK_STATUS_STATS,
                payload: globals.dataset
            }
            typing_message = append_message(`<span class="typing-dots">Analysing</span>`, "bot", true);
            start_typing_animation(typing_message.querySelector(".typing-dots"), "Analysing");
            await handle_api_call(data).then(response => {
                clearInterval(typing_message.querySelector(".typing-dots")._typingInterval);
                typing_message.remove();
                // console.log("POOLED_PREVALENCE_PACK_STATUS_ANALYSIS response:", response);
                if (typeof response.predictions_na === "string" && response.predictions_na.startsWith("Error:")) {
                    append_message("?? " + response.predictions_na, "bot", true);
                } else {
                    globals.report_plot_data['pooled_prevalence_pack_status'] = response.plot_data;
                    // console.log("Pooled prevalence pack status data:", response.plot_data);
                    show_image(response.pool_prevalence_pack_status, "Pooled prevalence analysis by pack status");
                }
                update_chat_state({ 'current_state': gb_states.METADATA_ANALYSIS.POOLED_PREVALENCE_TEMPERATURE_OF_SAMPLING_ANALYSIS });
                guided_bot_states();
            });
            break;
        case gb_states.METADATA_ANALYSIS.POOLED_PREVALENCE_TEMPERATURE_OF_SAMPLING_ANALYSIS:
            data = {
                endpoint: API_ENDPOINTS.R_POOLED_PREVALENCE_TEMPERATURE_OF_SAMPLING_STATS,
                payload: globals.dataset
            }
            typing_message = append_message(`<span class="typing-dots">Analysing</span>`, "bot", true);
            start_typing_animation(typing_message.querySelector(".typing-dots"), "Analysing");
            await handle_api_call(data).then(response => {
                clearInterval(typing_message.querySelector(".typing-dots")._typingInterval);
                typing_message.remove();
                // console.log("POOLED_PREVALENCE_TEMPERATURE_OF_SAMPLING_ANALYSIS response:", response);
                if (typeof response.predictions_na === "string" && response.predictions_na.startsWith("Error:")) {
                    append_message("?? " + response.predictions_na, "bot", true);
                } else {
                    globals.report_plot_data['pooled_prevalence_temperature_of_sampling'] = response.plot_data;
                    // console.log("Pooled prevalence temperature of sampling data:", response.plot_data);
                    show_image(response.pool_prevalence_temperature_of_sampling, "Pooled prevalence analysis by temperature of sampling");
                }
                update_chat_state({ 'current_state': gb_states.METADATA_ANALYSIS.POOLED_PREVALENCE_READY_TO_EAT_ANALYSIS });
                guided_bot_states();
            });
            break;
        case gb_states.METADATA_ANALYSIS.POOLED_PREVALENCE_READY_TO_EAT_ANALYSIS:
            data = {
                endpoint: API_ENDPOINTS.R_POOLED_PREVALENCE_READY_TO_EAT_STATS,
                payload: globals.dataset
            }
            typing_message = append_message(`<span class="typing-dots">Analysing</span>`, "bot", true);
            start_typing_animation(typing_message.querySelector(".typing-dots"), "Analysing");
            await handle_api_call(data).then(response => {
                clearInterval(typing_message.querySelector(".typing-dots")._typingInterval);
                typing_message.remove();
                // console.log("POOLED_PREVALENCE_READY_TO_EAT_ANALYSIS response:", response);
                if (typeof response.predictions_na === "string" && response.predictions_na.startsWith("Error:")) {
                    append_message("?? " + response.predictions_na, "bot", true);
                } else {
                    globals.report_plot_data['pooled_prevalence_ready_to_eat'] = response.plot_data;
                    // console.log("Pooled prevalence ready to eat data:", response.plot_data);
                    show_image(response.pool_prevalence_ready_to_eat, "Pooled prevalence analysis by ready to eat");
                }
                update_chat_state({ 'current_state': gb_states.METADATA_ANALYSIS.POOLED_PREVALENCE_COUNTRY_OF_SAMPLING_ANALYSIS });
                guided_bot_states();
            });
            break;
        case gb_states.METADATA_ANALYSIS.POOLED_PREVALENCE_COUNTRY_OF_SAMPLING_ANALYSIS:
            data = {
                endpoint: API_ENDPOINTS.R_POOLED_PREVALENCE_COUNTRY_OF_SAMPLING_STATS,
                payload: globals.dataset
            }
            typing_message = append_message(`<span class="typing-dots">Analysing</span>`, "bot", true);
            start_typing_animation(typing_message.querySelector(".typing-dots"), "Analysing");
            await handle_api_call(data).then(response => {
                clearInterval(typing_message.querySelector(".typing-dots")._typingInterval);
                typing_message.remove();
                // console.log("POOLED_PREVALENCE_COUNTRY_OF_SAMPLING_ANALYSIS response:", response);
                if (typeof response.predictions_na === "string" && response.predictions_na.startsWith("Error:")) {
                    append_message("?? " + response.predictions_na, "bot", true);
                } else {
                    show_dynamic_table(response.table, response.metadata);
                }
                update_chat_state({ 'current_state': gb_states.METADATA_ANALYSIS.METADATA_ANALYSIS_DETERMINE_APPLICABLE_VARIABLES });
                guided_bot_states();
            });
            break;
        case gb_states.METADATA_ANALYSIS.METADATA_ANALYSIS_DETERMINE_APPLICABLE_VARIABLES:
            data = {
                endpoint: API_ENDPOINTS.R_MULTILEVEL_DETERMINE_APPLICABLE_VARIABLES,
                payload: {
                    dataset: globals.dataset,
                    pathogen: pif_entities.pathogen,
                }
            }
            typing_message = append_message(`<span class="typing-dots">Determining applicable variables to perform meta-analysis</span>`, "bot", true);
            start_typing_animation(typing_message.querySelector(".typing-dots"), "Determining applicable variables to perform meta-analysis");
            await handle_api_call(data).then(response => {
                clearInterval(typing_message.querySelector(".typing-dots")._typingInterval);
                typing_message.remove();
                // console.log("METADATA_ANALYSIS_DETERMINE_APPLICABLE_VARIABLES response:", response);
                if (response && Object.keys(response).length === 0) {
                    append_message("No applicable variables found to perform multilevel meta analysis for the selected subset.", "bot", true);
                    update_chat_state({ 'current_state': gb_states.END, 'next_state': null, 'bot_pause_message': null });
                } else {
                    globals.applicable_variables = response;
                    update_chat_state({ 'current_state': gb_states.METADATA_ANALYSIS.SHOW_APPLICABLE_VARIABLES });
                }
                guided_bot_states();
            });
            break;
        case gb_states.METADATA_ANALYSIS.SHOW_APPLICABLE_VARIABLES:
            let variables_message = prepare_applicable_meta_analysis_variables(globals.applicable_variables);
            append_message(variables_message, "bot", true);
            globals.applicable_variable = await setup_applicable_variables_checkboxes();
            const formatted_applicable_variable = format_chosen_applicable_variable(globals.applicable_variable);
            globals.chosen_meta_analysis_variables.push(globals.applicable_variable);
            append_message(`Performing meta-analysis on <strong>${formatted_applicable_variable}</strong>`, "bot", true);
            update_chat_state({
                'current_state': globals.applicable_variable.toLowerCase(),

                'last_message_from_bot': true,
            });
            if (globals.chosen_meta_analysis_variables.length >= globals.applicable_variables.length) {
                globals.is_able_to_perform_another_meta_analysis = false;
            }
            guided_bot_states();
            break;
        case gb_states.METADATA_ANALYSIS.METADATA_ANALYSIS_FOOD_SUBCATEGORY:
            data = {
                endpoint: API_ENDPOINTS.R_MULTILEVEL_METADATA_ANALYSIS_FOOD_SUBCATEGORY,
                payload: globals.dataset
            }
            typing_message = append_message(`<span class="typing-dots">Analysing</span>`, "bot", true);
            start_typing_animation(typing_message.querySelector(".typing-dots"), "Analysing");
            await handle_api_call(data).then(async response => {
                clearInterval(typing_message.querySelector(".typing-dots")._typingInterval);
                typing_message.remove();
                show_image(response.bar_plot, "Number of records");
                show_image(response.ridge_plot, "Prevalence distribution");
                show_dynamic_table(response.table_data.table, response.table_data.metadata);
                show_image(response.funnel_plot, "Funnel plot by food subcategory");
                globals.report_texts[globals.applicable_variable.toLowerCase() + '_publication_bias'] = response.publication_bias[0];
                append_message(response.publication_bias, "bot", true);
                response.applicable_variable = "Food subcategory";
                // console.log("METADATA_ANALYSIS_FOOD_SUBCATEGORY response:", response);
                data = {
                    endpoint: API_ENDPOINTS.PY_METADATA_ANALYSIS_SUMMARY,
                    payload: response
                }
                typing_message = append_message(`<span class="typing-dots">Analysing</span>`, "bot", true);
                start_typing_animation(typing_message.querySelector(".typing-dots"), "Analysing");
                await handle_api_call(data).then(response2 => {
                    clearInterval(typing_message.querySelector(".typing-dots")._typingInterval);
                    typing_message.remove();
                    // console.log("PY_METADATA_ANALYSIS_SUMMARY response:", response2);
                    globals.report_texts[globals.applicable_variable.toLowerCase() + '_meta_analysis_summary'] = response2.meta_analysis_summary;
                    append_message(response2.meta_analysis_summary, "bot", true);
                    // Check if the user can perform another meta-analysis
                    if (globals.is_able_to_perform_another_meta_analysis) {
                        update_chat_state({ 'current_state': gb_states.CHAT_PAUSE, 'bot_pause_message': 'Would you like to run another meta-analysis?', 'next_state': gb_states.METADATA_ANALYSIS.SHOW_APPLICABLE_VARIABLES });
                    } else {
                        update_chat_state({ 'current_state': gb_states.CHAT_PAUSE, 'bot_pause_message': 'Would you like to obtain a report?', 'next_state': gb_states.GENERATE_REPORT });
                    }
                    guided_bot_states();
                })
            })
            break;
        case gb_states.METADATA_ANALYSIS.METADATA_ANALYSIS_FOOD_CLASS:
            data = {
                endpoint: API_ENDPOINTS.R_MULTILEVEL_METADATA_ANALYSIS_FOOD_CLASS,
                payload: globals.dataset
            }
            typing_message = append_message(`<span class="typing-dots">Analysing</span>`, "bot", true);
            start_typing_animation(typing_message.querySelector(".typing-dots"), "Analysing");
            await handle_api_call(data).then(async response => {
                clearInterval(typing_message.querySelector(".typing-dots")._typingInterval);
                typing_message.remove();
                show_image(response.bar_plot, "Number of records");
                show_image(response.ridge_plot, "Prevalence distribution");
                show_dynamic_table(response.table_data.table, response.table_data.metadata);
                show_image(response.funnel_plot, "Funnel plot by food class");
                globals.report_texts[globals.applicable_variable.toLowerCase() + '_publication_bias'] = response.publication_bias[0];
                append_message(response.publication_bias, "bot", true);
                response.applicable_variable = "Food class";
                // console.log("METADATA_ANALYSIS_FOOD_CLASS response:", response);
                data = {
                    endpoint: API_ENDPOINTS.PY_METADATA_ANALYSIS_SUMMARY,
                    payload: response
                }
                typing_message = append_message(`<span class="typing-dots">Analysing</span>`, "bot", true);
                start_typing_animation(typing_message.querySelector(".typing-dots"), "Analysing");
                await handle_api_call(data).then(response2 => {
                    clearInterval(typing_message.querySelector(".typing-dots")._typingInterval);
                    typing_message.remove();
                    // console.log("PY_METADATA_ANALYSIS_SUMMARY response:", response2);
                    globals.report_texts[globals.applicable_variable.toLowerCase() + '_meta_analysis_summary'] = response2.meta_analysis_summary;
                    append_message(response2.meta_analysis_summary, "bot", true);
                    // Check if the user can perform another meta-analysis
                    if (globals.is_able_to_perform_another_meta_analysis) {
                        update_chat_state({ 'current_state': gb_states.CHAT_PAUSE, 'bot_pause_message': 'Would you like to run another meta-analysis?', 'next_state': gb_states.METADATA_ANALYSIS.SHOW_APPLICABLE_VARIABLES });
                    } else {
                        update_chat_state({ 'current_state': gb_states.CHAT_PAUSE, 'bot_pause_message': 'Would you like to obtain a report?', 'next_state': gb_states.GENERATE_REPORT });
                    }
                    guided_bot_states();
                })
            })
            break;
        case gb_states.METADATA_ANALYSIS.METADATA_ANALYSIS_FOOD_SUBCLASS:
            data = {
                endpoint: API_ENDPOINTS.R_MULTILEVEL_METADATA_ANALYSIS_FOOD_SUBCLASS,
                payload: globals.dataset
            }
            typing_message = append_message(`<span class="typing-dots">Analysing</span>`, "bot", true);
            start_typing_animation(typing_message.querySelector(".typing-dots"), "Analysing");
            await handle_api_call(data).then(async response => {
                clearInterval(typing_message.querySelector(".typing-dots")._typingInterval);
                typing_message.remove();
                show_image(response.bar_plot, "Number of records");
                show_image(response.ridge_plot, "Prevalence distribution");
                show_dynamic_table(response.table_data.table, response.table_data.metadata);
                show_image(response.funnel_plot, "Funnel plot by food subclass");
                globals.report_texts[globals.applicable_variable.toLowerCase() + '_publication_bias'] = response.publication_bias[0];
                append_message(response.publication_bias, "bot", true);
                response.applicable_variable = "Food subclass";
                // console.log("METADATA_ANALYSIS_FOOD_SUBCLASS response:", response);
                data = {
                    endpoint: API_ENDPOINTS.PY_METADATA_ANALYSIS_SUMMARY,
                    payload: response
                }
                typing_message = append_message(`<span class="typing-dots">Analysing</span>`, "bot", true);
                start_typing_animation(typing_message.querySelector(".typing-dots"), "Analysing");
                await handle_api_call(data).then(response2 => {
                    clearInterval(typing_message.querySelector(".typing-dots")._typingInterval);
                    typing_message.remove();
                    // console.log("PY_METADATA_ANALYSIS_SUMMARY response:", response2);
                    globals.report_texts[globals.applicable_variable.toLowerCase() + '_meta_analysis_summary'] = response2.meta_analysis_summary;
                    append_message(response2.meta_analysis_summary, "bot", true);
                    // Check if the user can perform another meta-analysis
                    if (globals.is_able_to_perform_another_meta_analysis) {
                        update_chat_state({ 'current_state': gb_states.CHAT_PAUSE, 'bot_pause_message': 'Would you like to run another meta-analysis?', 'next_state': gb_states.METADATA_ANALYSIS.SHOW_APPLICABLE_VARIABLES });
                    } else {
                        update_chat_state({ 'current_state': gb_states.CHAT_PAUSE, 'bot_pause_message': 'Would you like to obtain a report?', 'next_state': gb_states.GENERATE_REPORT });
                    }
                    guided_bot_states();
                })
            })
            break;
        case gb_states.METADATA_ANALYSIS.METADATA_ANALYSIS_FOOD_CLASS_SPECIE:
            data = {
                endpoint: API_ENDPOINTS.R_MULTILEVEL_METADATA_ANALYSIS_FOOD_CLASS_SPECIE,
                payload: globals.dataset
            }
            typing_message = append_message(`<span class="typing-dots">Analysing</span>`, "bot", true);
            start_typing_animation(typing_message.querySelector(".typing-dots"), "Analysing");
            await handle_api_call(data).then(async response => {
                clearInterval(typing_message.querySelector(".typing-dots")._typingInterval);
                typing_message.remove();
                show_image(response.bar_plot, "Number of records");
                show_image(response.ridge_plot, "Prevalence distribution");
                show_dynamic_table(response.table_data.table, response.table_data.metadata);
                show_image(response.funnel_plot, "Funnel plot by food class specie");
                globals.report_texts[globals.applicable_variable.toLowerCase() + '_publication_bias'] = response.publication_bias[0];
                append_message(response.publication_bias, "bot", true);
                response.applicable_variable = "Food class specie";
                // console.log("METADATA_ANALYSIS_FOOD_CLASS_SPECIE response:", response);
                data = {
                    endpoint: API_ENDPOINTS.PY_METADATA_ANALYSIS_SUMMARY,
                    payload: response
                }
                typing_message = append_message(`<span class="typing-dots">Analysing</span>`, "bot", true);
                start_typing_animation(typing_message.querySelector(".typing-dots"), "Analysing");
                await handle_api_call(data).then(response2 => {
                    clearInterval(typing_message.querySelector(".typing-dots")._typingInterval);
                    typing_message.remove();
                    // console.log("PY_METADATA_ANALYSIS_SUMMARY response:", response2);
                    globals.report_texts[globals.applicable_variable.toLowerCase() + '_meta_analysis_summary'] = response2.meta_analysis_summary;
                    append_message(response2.meta_analysis_summary, "bot", true);
                    // Check if the user can perform another meta-analysis
                    if (globals.is_able_to_perform_another_meta_analysis) {
                        update_chat_state({ 'current_state': gb_states.CHAT_PAUSE, 'bot_pause_message': 'Would you like to run another meta-analysis?', 'next_state': gb_states.METADATA_ANALYSIS.SHOW_APPLICABLE_VARIABLES });
                    } else {
                        update_chat_state({ 'current_state': gb_states.CHAT_PAUSE, 'bot_pause_message': 'Would you like to obtain a report?', 'next_state': gb_states.GENERATE_REPORT });
                    }
                    guided_bot_states();
                })
            })
            break;
        case gb_states.METADATA_ANALYSIS.METADATA_ANALYSIS_ORGAN_SAMPLED:
            data = {
                endpoint: API_ENDPOINTS.R_MULTILEVEL_METADATA_ANALYSIS_ORGAN_SAMPLED,
                payload: globals.dataset
            }
            typing_message = append_message(`<span class="typing-dots">Analysing</span>`, "bot", true);
            start_typing_animation(typing_message.querySelector(".typing-dots"), "Analysing");
            await handle_api_call(data).then(async response => {
                clearInterval(typing_message.querySelector(".typing-dots")._typingInterval);
                typing_message.remove();
                // console.log("METADATA_ANALYSIS_ORGAN_SAMPLED response:", response);
                show_image(response.bar_plot, "Number of records");
                show_image(response.ridge_plot, "Prevalence distribution");
                show_dynamic_table(response.table_data.table, response.table_data.metadata);
                show_image(response.funnel_plot, "Funnel plot by organ sampled");
                globals.report_texts[globals.applicable_variable.toLowerCase() + '_publication_bias'] = response.publication_bias[0];
                append_message(response.publication_bias, "bot", true);
                response.applicable_variable = "Organ sampled";
                data = {
                    endpoint: API_ENDPOINTS.PY_METADATA_ANALYSIS_SUMMARY,
                    payload: response
                }
                typing_message = append_message(`<span class="typing-dots">Analysing</span>`, "bot", true);
                start_typing_animation(typing_message.querySelector(".typing-dots"), "Analysing");
                await handle_api_call(data).then(response2 => {
                    clearInterval(typing_message.querySelector(".typing-dots")._typingInterval);
                    typing_message.remove();
                    // console.log("PY_METADATA_ANALYSIS_SUMMARY response:", response2);
                    globals.report_texts[globals.applicable_variable.toLowerCase() + '_meta_analysis_summary'] = response2.meta_analysis_summary;
                    append_message(response2.meta_analysis_summary, "bot", true);
                    // Check if the user can perform another meta-analysis
                    if (globals.is_able_to_perform_another_meta_analysis) {
                        update_chat_state({ 'current_state': gb_states.CHAT_PAUSE, 'bot_pause_message': 'Would you like to run another meta-analysis?', 'next_state': gb_states.METADATA_ANALYSIS.SHOW_APPLICABLE_VARIABLES });
                    } else {
                        update_chat_state({ 'current_state': gb_states.CHAT_PAUSE, 'bot_pause_message': 'Would you like to obtain a report?', 'next_state': gb_states.GENERATE_REPORT });
                    }
                    guided_bot_states();
                })
            })
            break;
        case gb_states.METADATA_ANALYSIS.METADATA_ANALYSIS_ESSAY_DETECTION:
            data = {
                endpoint: API_ENDPOINTS.R_MULTILEVEL_METADATA_ANALYSIS_ESSAY_DETECTION,
                payload: globals.dataset
            }
            typing_message = append_message(`<span class="typing-dots">Analysing</span>`, "bot", true);
            start_typing_animation(typing_message.querySelector(".typing-dots"), "Analysing");
            await handle_api_call(data).then(async response => {
                clearInterval(typing_message.querySelector(".typing-dots")._typingInterval);
                typing_message.remove();
                // console.log("METADATA_ANALYSIS_ESSAY_DETECTION response:", response);
                // console.log("Chat images:", globals.report_images);
                show_image(response.bar_plot, "Number of records");
                show_image(response.ridge_plot, "Prevalence distribution");
                show_dynamic_table(response.table_data.table, response.table_data.metadata);
                show_image(response.funnel_plot, "Funnel plot by essay detection");
                globals.report_texts[globals.applicable_variable.toLowerCase() + '_publication_bias'] = response.publication_bias[0];
                append_message(response.publication_bias, "bot", true);
                response.applicable_variable = "Essay detection";
                data = {
                    endpoint: API_ENDPOINTS.PY_METADATA_ANALYSIS_SUMMARY,
                    payload: response
                }
                typing_message = append_message(`<span class="typing-dots">Analysing</span>`, "bot", true);
                start_typing_animation(typing_message.querySelector(".typing-dots"), "Analysing");
                await handle_api_call(data).then(response2 => {
                    clearInterval(typing_message.querySelector(".typing-dots")._typingInterval);
                    typing_message.remove();
                    // console.log("METADATA_ANALYSIS_SUMMARY response:", response2);
                    globals.report_texts[globals.applicable_variable.toLowerCase() + '_meta_analysis_summary'] = response2.meta_analysis_summary;
                    append_message(response2.meta_analysis_summary, "bot", true);
                    // Check if the user can perform another meta-analysis
                    if (globals.is_able_to_perform_another_meta_analysis) {
                        update_chat_state({ 'current_state': gb_states.CHAT_PAUSE, 'bot_pause_message': 'Would you like to run another meta-analysis?', 'next_state': gb_states.METADATA_ANALYSIS.SHOW_APPLICABLE_VARIABLES });
                    } else {
                        update_chat_state({ 'current_state': gb_states.CHAT_PAUSE, 'bot_pause_message': 'Would you like to obtain a report?', 'next_state': gb_states.GENERATE_REPORT });
                    }
                    guided_bot_states();
                })
            })
            break;
        case gb_states.METADATA_ANALYSIS.METADATA_ANALYSIS_MEAN_CONCENTRATION:
            data = {
                endpoint: API_ENDPOINTS.R_MULTILEVEL_METADATA_ANALYSIS_MEAN_CONCENTRATION,
                payload: globals.dataset
            }
            typing_message = append_message(`<span class="typing-dots">Analysing</span>`, "bot", true);
            start_typing_animation(typing_message.querySelector(".typing-dots"), "Analysing");
            await handle_api_call(data).then(async response => {
                clearInterval(typing_message.querySelector(".typing-dots")._typingInterval);
                typing_message.remove();
                // console.log("METADATA_ANALYSIS_MEAN_CONCENTRATION response:", response);
                // console.log("Chat tables:", globals.report_tables);
                show_dynamic_table(response.table_data.table, response.table_data.metadata);
                response.applicable_variable = "Mean concentration";
                data = {
                    endpoint: API_ENDPOINTS.PY_METADATA_ANALYSIS_SUMMARY,
                    payload: response
                }
                typing_message = append_message(`<span class="typing-dots">Analysing</span>`, "bot", true);
                start_typing_animation(typing_message.querySelector(".typing-dots"), "Analysing");
                await handle_api_call(data).then(response2 => {
                    clearInterval(typing_message.querySelector(".typing-dots")._typingInterval);
                    typing_message.remove();
                    // console.log("METADATA_ANALYSIS_SUMMARY response:", response2);
                    globals.report_texts[globals.applicable_variable.toLowerCase() + '_meta_analysis_summary'] = response2.meta_analysis_summary;
                    append_message(response2.meta_analysis_summary, "bot", true);
                    // Check if the user can perform another meta-analysis
                    if (globals.is_able_to_perform_another_meta_analysis) {
                        update_chat_state({ 'current_state': gb_states.CHAT_PAUSE, 'bot_pause_message': 'Would you like to run another meta-analysis?', 'next_state': gb_states.METADATA_ANALYSIS.SHOW_APPLICABLE_VARIABLES });
                    } else {
                        update_chat_state({ 'current_state': gb_states.CHAT_PAUSE, 'bot_pause_message': 'Would you like to obtain a report?', 'next_state': gb_states.GENERATE_REPORT });
                    }
                    guided_bot_states();
                })

            })
            break;
        case gb_states.GENERATE_REPORT:
            // console.log("report_texts:", globals.report_texts);
            // console.log("report_images:", globals.report_images);
            // console.log("report_plot_data:", globals.report_plot_data);
            // console.log("report_tables:", globals.report_tables);
            // console.log("chosen applicable variables:", globals.chosen_meta_analysis_variables);
            data = {
                endpoint: API_ENDPOINTS.PY_GENERATE_REPORT,
                payload: {
                    report_texts: globals.report_texts,
                    report_plot_data: globals.report_plot_data,
                    report_tables: globals.report_tables,
                    meta_analysis_variables: globals.chosen_meta_analysis_variables,
                }
            }
            typing_message = append_message(`<span class="typing-dots">Generating report</span>`, "bot", true);
            start_typing_animation(typing_message.querySelector(".typing-dots"), "Generating report");
            chat_box.scrollTop = chat_box.scrollHeight;
            try {
                await handle_api_call(data).then(async response => {
                    // console.log("PY_GENERATE_REPORT response:", response);
                    data = {
                        endpoint: API_ENDPOINTS.R_GENERATE_REPORT,
                        payload: {
                            report_rmd: response.report,
                            report_images: globals.report_images,
                            report_tables: globals.report_tables,
                            report_title: "Report on the Prevalence of " + pif_entities.agent + " in " + pif_entities.food_category + " - " + pif_entities.food_subcategory.join("; ")
                        }
                    }
                    await handle_api_call(data).then(response3 => {
                        clearInterval(typing_message.querySelector(".typing-dots")._typingInterval);
                        typing_message.remove();
                        if (response3 instanceof Blob) {
                            const url = window.URL.createObjectURL(response3);
                            window.open(url, '_blank');
                            append_message('Report generated successfully.', "bot", true);
                            update_chat_state({ 'current_state': gb_states.END });
                            guided_bot_states();
                        }
                    });
                });
            } catch (error) {
                clearInterval(typing_message.querySelector(".typing-dots")._typingInterval);
                typing_message.remove();
                append_message("?? Report generation failed. Contact support for assistance.", "bot", true);
            }
            break;
        case gb_states.END:
            // Handle end of workflow
            append_message("If you wish to explore other subsets of pathogens and foods, click on the Reset button. Thank you for using PIF.", "bot", true);
            chat_box.scrollTop = chat_box.scrollHeight;
            update_chat_state({ 'current_state': gb_states.IDLE, 'waiting_for_bot_response': false });
            break;
    }
}

// Functions to handle subset selection trees
async function fetch_pathogen_type_tree() {
    let response = await fetch('data/pathogen_tree_categories.json');
    return response.json();
}

// Function to fetch agent tree based on selected pathogen
async function fetch_agent_tree() {
    const formattedPathogen = lowercase_and_remove_spaces(pif_entities.pathogen);
    const endpoint = `data/pathogen_${formattedPathogen}_tree.json`;
    // console.log("Fetching agent tree from:", endpoint);

    let response = await fetch(endpoint);
    return response.json();
}

// Function to fetch food category tree based on selected pathogen and agent
async function fetch_food_category_tree() {
    const formattedPathogen = lowercase_and_remove_spaces(pif_entities.pathogen);
    const formattedAgent = lowercase_and_remove_spaces(pif_entities.agent);
    const endpoint = `data/${formattedPathogen}_${formattedAgent}_food_categories.json`;
    // console.log("Fetching food category tree from:", endpoint);

    let response = await fetch(endpoint);
    return response.json();
}

// Function to fetch food subcategory tree based on selected pathogen, agent, and food category
async function fetch_food_subcategory_tree() {
    const formattedPathogen = lowercase_and_remove_spaces(pif_entities.pathogen);
    const formattedAgent = lowercase_and_remove_spaces(pif_entities.agent);
    const formattedCategory = lowercase_and_remove_spaces(pif_entities.food_category);
    const endpoint = `data/${formattedPathogen}_${formattedAgent}_${formattedCategory}.json`;
    // console.log("Fetching food subcategory tree from:", endpoint);

    let response = await fetch(endpoint);
    return response.json();
}

async function setup_chat_pause_checkboxes() {
    document.querySelectorAll('.chatbot-question-option input[type="checkbox"]').forEach(checkbox => {
        checkbox.addEventListener("change", function () {
            if (this.checked) {
                // Uncheck all others
                document.querySelectorAll('.chatbot-question-option input[type="checkbox"]').forEach(cb => {
                    if (cb !== this) cb.checked = false;
                });
                // check what is the chosen option
                const chosen_applicable_variable = this.value;

                if (chosen_applicable_variable === "yes") {
                    update_chat_state({ 'current_state': csm_variables.next_state, 'next_state': null, 'bot_pause_message': null });
                    guided_bot_states();
                } else if (chosen_applicable_variable === "no") {
                    if (csm_variables.bot_pause_message == 'Would you like to run another meta-analysis?') {
                        setTimeout(() => {
                            update_chat_state({ 'current_state': gb_states.CHAT_PAUSE, 'bot_pause_message': 'Would you like to obtain a report?', 'next_state': gb_states.GENERATE_REPORT });
                            guided_bot_states();
                            chat_box.scrollTop = chat_box.scrollHeight;
                        }, 500);
                    } else {
                        update_chat_state({ 'current_state': gb_states.END, 'next_state': null, 'bot_pause_message': null });
                        guided_bot_states();
                    }
                }

                // Optionally: disable all after one is chosen
                document.querySelectorAll('.chatbot-question-option input').forEach(cb => {
                    cb.disabled = true;
                    cb.parentElement.classList.add("disabled");
                });
            }
        });
    });
}

// Initialize guided bot
export function initialize_guided_bot() {
    update_chat_state({ 'current_state': gb_states.TREE.SELECT_PATHOGEN_TYPE });
    guided_bot_states();
}