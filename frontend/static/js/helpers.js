// Helper functions for formatting, string manipulation, etc.

import { globals, pif_entities } from './globals.js';

export function format_entity_data(entities) {
    // console.log("Formatting entity data:", entities);
    const outputLines = [];

    for (const key in entities) {
        if (key === 'query_template' || entities[key] === null) {
            continue;
        }
        outputLines.push(`${key}: ${entities[key]}`);
    }

    let outputMessage = "Your question matched the following PIF database schema: <ul>";

    for (const line of outputLines) {
        outputMessage += `<li>${line}</li>`;
    }

    outputMessage += "</ul>";

    return outputMessage;
}

export function lowercase_and_remove_spaces(data) {
    return data.toLowerCase().replace(/\s+/g, "_");
}

export function format_chosen_applicable_variable(inputString) {
    const withoutPrefix = inputString.replace('METADATA_ANALYSIS_', '');
    const formattedParts = withoutPrefix.split('_').map(word => {
        if (!word) return '';
        return word.charAt(0).toUpperCase() + word.slice(1).toLowerCase();
    });
    return formattedParts.join(' ');
}

export function prepare_applicable_meta_analysis_variables(variables_list) {
    let message = `<div class="applicable-variables-options"><span>Meta-analysis can be done by:</span>`;

    // Get the list of already chosen variables from the state
    const chosenVariables = globals.chosen_meta_analysis_variables || [];

    for (const variable of variables_list) {
        const formattedVariable = variable
            .toLowerCase()
            .replace(/_/g, ' ')
            .replace(/\b\w/g, char => char.toUpperCase())
            .replace(/^(?:\w+\s+){2}/, '');

        // Check if the variable has been chosen before
        const isDisabled = chosenVariables.includes(variable);
        const disabledAttribute = isDisabled ? 'disabled' : '';
        const disabledClass = isDisabled ? 'disabled' : '';

        message += `<label class="applicable-variables-option ${disabledClass}">
                            <input type="checkbox" name="applicable-variables" value="${variable}" ${disabledAttribute}>
                            <span class="checkbox-custom"></span>
                            <strong>${formattedVariable}</strong>
                        </label>`;
    }

    message += "</div><br><br>Which one would you like to analyze?";
    return message;
}

export function handle_selected_subcategories() {
    // Create array of all subcategories
    const allSubcategories = [];
    const subcategories = pif_entities.food_subcategory.split("; ");
    subcategories.forEach(subcategory => {
        allSubcategories.push(subcategory);
    });
    // Remove 'All' from the array
    const index = allSubcategories.indexOf("All");
    if (index > -1) {
        allSubcategories.splice(index, 1);
    }
    pif_entities.food_subcategory = allSubcategories;
}