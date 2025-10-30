// State management functions

import { csm_variables } from './globals.js';

export function update_chat_state(newState) {
    Object.assign(csm_variables, newState);
    // console.log("Chat state updated:", csm_variables);
}