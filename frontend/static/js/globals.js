// Global variables and constants


export const oc_states = {
    INIT: 'open_chat_init',
    IDLE: 'open_chat_idle',
    ANSWER_USER_QUESTION: 'open_chat_answer_user_question',
};

export const gb_states = {
    CHAT_PAUSE: 'chat_pause',
    GENERATE_REPORT: 'generate_report',
    END: 'end',
    TREE: {
        SELECT_PATHOGEN_TYPE: 'tree_select_pathogen',
        SELECT_AGENT: 'tree_select_agent',
        SELECT_FOOD_CATEGORY: 'tree_select_food_category',
        SELECT_FOOD_SUBCATEGORY: 'tree_select_food_subcategory',
        SELECT_FOOD_CLASS: 'tree_select_food_class'
    },
    METADATA_ANALYSIS: {
        INIT: 'metadata_analysis_init',
        LOAD_DATASET: 'data_analysis_load_dataset',
        DATA_PREP: 'data_analysis_data_prep',
        DESCRIPTIVE_ANALYSIS: 'data_analysis_descriptive',
        DESCRIPTIVE_SUMMARY: 'descriptive_summary',
        WORDCLOUD_FOOD_ANALYSIS: 'wordcloud_food_analysis',
        WORDCLOUD_ANALYTICAL_METHODS_ANALYSIS: 'wordcloud_analytical_methods_analysis',
        POOLED_PREVALENCE_YEAR_ANALYSIS: 'pooled_prevalence_year_analysis',
        POOLED_PREVALENCE_SAMPLING_STAGE_ANALYSIS: 'pooled_prevalence_sampling_stage_analysis',
        POOLED_PREVALENCE_PACK_STATUS_ANALYSIS: 'pooled_prevalence_pack_status_analysis',
        POOLED_PREVALENCE_TEMPERATURE_OF_SAMPLING_ANALYSIS: 'pooled_prevalence_temperature_of_sampling_analysis',
        POOLED_PREVALENCE_READY_TO_EAT_ANALYSIS: 'pooled_prevalence_ready_to_eat_analysis',
        POOLED_PREVALENCE_COUNTRY_OF_SAMPLING_ANALYSIS: 'pooled_prevalence_country_of_sampling_analysis',
        METADATA_ANALYSIS_DETERMINE_APPLICABLE_VARIABLES: 'metadata_analysis_determine_applicable_variables',
        SHOW_APPLICABLE_VARIABLES: 'metadata_analysis_show_applicable_variables',
        METADATA_ANALYSIS_FOOD_SUBCATEGORY: 'metadata_analysis_food_subcategory',
        METADATA_ANALYSIS_FOOD_CLASS: 'metadata_analysis_food_class',
        METADATA_ANALYSIS_FOOD_SUBCLASS: 'metadata_analysis_food_subclass',
        METADATA_ANALYSIS_FOOD_CLASS_SPECIE: 'metadata_analysis_food_class_specie',
        METADATA_ANALYSIS_ORGAN_SAMPLED: 'metadata_analysis_organ_sampled',
        METADATA_ANALYSIS_ESSAY_DETECTION: 'metadata_analysis_essay_detection',
        METADATA_ANALYSIS_MEAN_CONCENTRATION: 'metadata_analysis_mean_concentration'
    }
};

// API endpoints
export const API_ENDPOINTS = {
    // Itentionally omitted
};

// PIF variables to track user selections on the guided and open modes
export let pif_entities = {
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
};

// Chat state management variables
export let csm_variables = {
    // variable to store the current state of the chat
    current_state: null,
    // Open Chat variables 
    waiting_for_bot_response: false, // variable to indicate if the bot is processing a response
    last_message_from_bot: false, // variable to indicate if the last message was from the bot
    last_user_message: null, // variable to store the last message from the user
    // Guided bot variables 
    bot_pause_message: null, // variable to store the bot's pause message
    next_state: null, // variable to store the next state of the chat when paused
};

// Global variables to store data and report contents
export const globals = {
    // Api returned consistent data
    dataset: null,
    descriptive_stats: null,
    // Variables to store report contents
    report_texts: {},
    report_images: [],
    report_plot_data: {},
    report_tables: [],
    // Meta-analysis applicable variables
    chosen_meta_analysis_variables: [],
    applicable_variables: null,
    applicable_variable: null,
    is_able_to_perform_another_meta_analysis: true,
};