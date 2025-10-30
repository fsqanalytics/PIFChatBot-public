# PIFChatBot: An Intelligent Agent for the Pathogens in Foods Database

PIFChatBot is an advanced AI-powered chatbot designed to provide a sophisticated, user-friendly interface for exploring the **Pathogens-in-Foods (PIF) database**. It combines a guided statistical analysis workflow with an open-ended natural language query system, enabling both researchers and non-experts to perform complex data analysis and generate publication-ready reports.

## Key Features

- **Dual Interaction Modes:**
    - **Guided Meta-Analysis:** A step-by-step wizard that guides users through selecting a dataset, performing descriptive statistics, and running multilevel meta-analyses on various moderators.
    - **Open Chat Exploration:** A powerful RAG-based chatbot that allows users to ask natural language questions about the database (e.g., "What is the prevalence of Salmonella in raw chicken in Europe?").

- **Dynamic Report Generation:** Automatically generates comprehensive, publication-quality PDF reports summarizing the results of a guided analysis session, complete with plots, tables, and AI-generated text interpretations.

- **Advanced AI Integration:** Utilizes a local, tool-calling Small Language Model (SLM) to understand user intent, extract entities, and summarize complex statistical outputs.

- **Modular Microservice Architecture:** Built with separate, communicating services for the user interface, the AI core, and the statistical engine, ensuring scalability and maintainability.

## System Architecture

The PIFChatBot operates on a microservice architecture composed of three main components:

1.  **Frontend (Flask & Vanilla JS):** A lightweight web server that provides the user interface. It manages the conversational flow and communicates with the backend services via REST APIs.
2.  **Python Backend (Intelligent Agent Core):** The "brain" of the system. It uses Flask to expose an API that handles AI-related tasks. It runs a local SLM via Ollama to power a tool-using agent, performs database queries (MongoDB), and generates the structure for dynamic reports.
3.  **R Backend (Statistical Engine):** A dedicated statistical server built with Plumber. It exposes endpoints for data preprocessing, descriptive statistics, multilevel meta-analysis (using `metafor`), and final PDF report rendering (using `rmarkdown`).

 
*(You can create a simple diagram and upload it to replace this link)*

## Technology Stack

- **Frontend:**
  - Flask (for serving the SPA)
  - HTML5, CSS3, JavaScript (ES6+)

- **Python Backend (AI Core):**
  - **Framework:** Flask
  - **AI & LLM:** Ollama, `deepseek-r1-tool-calling:14b`
  - **Database:** MongoDB

- **R Backend (Statistics):**
  - **API:** Plumber
  - **Core Analysis:** `metafor`, `dplyr`, `tidyr`
  - **Reporting:** `rmarkdown`, `knitr`, `kableExtra`
  - **Plotting:** `ggplot2`, `ggridges`