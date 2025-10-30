import { globals } from './globals.js';
import { append_message, chat_box } from './dom.js';

export function show_image(base64Image, title) {
    // add image and imageId to report_images
    globals.report_images.push({ image: base64Image, imageId: 'Figure ' + (globals.report_images.length + 1), label: title });

    const container = document.createElement('div');
    container.className = 'bot-message visualization-message';

    // Optional: Add a title for context
    if (title) {
        const heading = document.createElement('div');
        heading.textContent = title;
        container.appendChild(heading);
    }

    const img = document.createElement('img');
    img.src = `data:image/png;base64,${base64Image}`;  // Use data URI scheme
    container.appendChild(img);

    // Append the image to the chat box
    // append_message(container.outerHTML, "bot", true);
    append_message(container.outerHTML, "bot", true);
}

export function show_dynamic_table(data, metadata) {
    // add table and table title to report_tables
    globals.report_tables.push({ table: data, tableId: 'Table ' + (globals.report_tables.length + 1), metadata: metadata });
    // console.log("report_tables:", globals.report_tables);

    if (!Array.isArray(data) || data.length === 0) {
        const msg = document.createElement("em");
        msg.textContent = "No data available";
        return msg;
    }

    const container = document.createElement('div');
    container.className = 'bot-message visualization-message';

    if (metadata.table_title) {
        const heading = document.createElement('div');
        heading.textContent = metadata.table_title;
        container.appendChild(heading);
    }

    const columns = Array.from(
        data.reduce((cols, row) => {
            Object.keys(row).forEach(key => cols.add(key));
            return cols;
        }, new Set())
    );

    const table = document.createElement('table');
    table.style.borderCollapse = "collapse";
    table.style.width = "100%";
    table.style.margin = "1em 0";
    // Table header
    const thead = document.createElement('thead');
    const trHead = document.createElement('tr');
    columns.forEach(col => {
        const th = document.createElement('th');
        th.textContent = col;
        th.style.border = "1px solid #ccc";
        th.style.padding = "6px 10px";
        th.style.background = "#f4f4f4";
        th.style.textAlign = "left";
        trHead.appendChild(th);
    });
    thead.appendChild(trHead);
    table.appendChild(thead);

    // Table body
    const tbody = document.createElement('tbody');
    data.forEach(row => {
        const tr = document.createElement('tr');
        columns.forEach(col => {
            const td = document.createElement('td');
            let val = row[col];
            if (typeof val === 'number' && !Number.isInteger(val)) {
                val = val.toFixed(3);
            }
            td.textContent = (val !== undefined && val !== null) ? val : '';
            td.style.border = "1px solid #ccc";
            td.style.padding = "6px 10px";
            tr.appendChild(td);
        });
        tbody.appendChild(tr);
    });
    table.appendChild(tbody);

    container.appendChild(table);
    // Append the image to the chat box
    append_message(container.outerHTML, "bot", true);
}

export function show_tree(treeData, selectionMode = "single") {
    return new Promise((resolve) => {
        const selectedItems = new Set();
        let selectionActive = true;
        const isSingleSelection = selectionMode === "single";

        // Create tree container with submit button
        const treeWrapper = document.createElement("div");
        treeWrapper.classList.add("message", "bot");
        treeWrapper.innerHTML = `
            <div class="bot-text">
                <div class="tree-wrapper-horizontal">
                    <div class="tree-container">
                        <div class="tree-svg-container"></div>
                    </div>
                </div>
            </div>`;
        chat_box.appendChild(treeWrapper);

        const container = treeWrapper.querySelector(".tree-svg-container");
        const submitBtn = document.getElementById("submit-selection");

        // Initial dimensions
        const width = 800;
        const dx = 20;
        const dy = width / 6;

        const treeLayout = d3.tree().nodeSize([dx, dy]);
        const root = d3.hierarchy(treeData);
        root.x0 = dy / 2;
        root.y0 = 0;

        // Compute layout
        treeLayout(root);
        const nodes = root.descendants();
        const links = root.links();

        // Determine tree bounds with proper padding
        const minX = d3.min(nodes, d => d.x);
        const maxX = d3.max(nodes, d => d.x);
        const minY = d3.min(nodes, d => d.y) - 50; // Extra left padding
        const maxY = d3.max(nodes, d => d.y) + 50; // Extra right padding

        // Calculate dimensions
        let treeHeight = maxX - minX;
        const treeWidth = maxY - minY;

        // Adjust height for children nodes equals to one
        if (treeHeight === 0) {
            treeHeight = 50;
        }

        // Create SVG with proper viewBox to prevent blank space
        const svg = d3.select(container).append("svg")
            .attr("viewBox", `${minY} ${minX} ${treeWidth} ${treeHeight}`)
            .style("font", "12px sans-serif")
            .style("overflow", "visible")
            .style("width", "100%")
            .style("height", "auto");

        const g = svg.append("g")
            .attr("transform", `translate(${-minY},0)`); // Align to left

        let i = 0;

        function handle_node_click(event, d) {
            if (!selectionActive || d === root) return;

            const name = d.data.name;

            if (isSingleSelection) {
                // Clear previous selection for single-select mode
                selectedItems.clear();

                // Clear all previous selections visually
                g.selectAll("g.node").each(function (node) {
                    d3.select(this).select("text")
                        .style("fill", "black")
                        .style("font-weight", "normal");
                    d3.select(this).select("circle")
                        .style("fill", "#b3d9ff");
                });

                // check if the clicked node is 'All'
                if (name === "All") {
                    // Select all nodes
                    nodes.forEach(node => {
                        selectedItems.add(node.data.name);
                    });
                    selectedItems.delete(root.data.name); // remove first item (parent node) from selectedItems
                } else {
                    // Add the clicked node to the selection
                    selectedItems.add(name);
                }
            } else {

                // Handle click toggle
                if (name === "All") {
                    // Determine if we are selecting or deselecting all
                    const isDeselectingAll = selectedItems.has("All");

                    selectedItems.clear(); // Always start fresh

                    if (!isDeselectingAll) {
                        // If we were not deselecting, select all nodes
                        nodes.forEach(node => {
                            const nodeName = node.data.name;
                            if (nodeName !== root.data.name) { // Select everything including 'All'
                                selectedItems.add(nodeName);
                            }
                        });
                    }
                    // If we were deselecting, selectedItems remains empty, effectively deselecting all.
                } else {
                    // Toggle individual item
                    if (selectedItems.has(name)) {
                        selectedItems.delete(name);
                    } else {
                        selectedItems.add(name);
                    }

                    // After toggle, check if all other nodes are selected to sync the "All" button
                    const allOtherNodes = nodes
                        .map(n => n.data.name)
                        .filter(n => n !== root.data.name && n !== "All");

                    const allSelected = allOtherNodes.every(n => selectedItems.has(n));

                    if (allSelected) {
                        selectedItems.add("All");
                    } else {
                        selectedItems.delete("All");
                    }
                }
            }

            // === Update visuals for all nodes based on the new selection state ===
            updateAllNodeVisuals();

            // Update button state based on selection
            submitBtn.disabled = selectedItems.size === 0;
        }

        /**
         * Helper function to update the visual style of all nodes
         * based on the current `selectedItems` set.
         */
        function updateAllNodeVisuals() {
            g.selectAll("g.node").each(function (node) {
                const nodeName = node.data.name;
                const isSelected = selectedItems.has(nodeName);

                d3.select(this).select("text")
                    .style("fill", isSelected ? "red" : "black")
                    .style("font-weight", isSelected ? "bold" : "normal");

                d3.select(this).select("circle")
                    .style("fill", isSelected ? "#ffcccc" : "#b3d9ff");
            });
        }

        // Update function for tree rendering
        function update(source) {
            treeLayout(root);
            const nodes = root.descendants();
            const links = root.links();

            const node = g.selectAll("g.node")
                .data(nodes, d => d.id || (d.id = ++i));

            const nodeEnter = node.enter().append("g")
                .attr("class", "node")
                .attr("transform", d => `translate(${d.y},${d.x})`)
                .on("click", handle_node_click);

            // Special handling for root node
            nodeEnter.each(function (d) {
                const node = d3.select(this);

                node.append("circle")
                    .attr("r", 6)
                    .style("fill", "#b3d9ff");

                node.append("text")
                    .attr("dy", "0.35em")
                    .attr("x", d => (d.children || d._children) ? -15 : 15)
                    .attr("text-anchor", d => (d.children || d._children) ? "end" : "start")
                    .text(d.data.name)
                    .style("font-size", d => {
                        const length = d.data.name.length;
                        return length > 50 ? "10px" : "12px";
                    });

            });

            g.selectAll("path.link")
                .data(links)
                .enter().append("path")
                .attr("class", "link")
                .attr("d", d3.linkHorizontal()
                    .x(d => d.y - 6)
                    .y(d => d.x))
                .style("fill", "none")
                .style("stroke", "black")
                .style("stroke-width", 0.5);
        }

        // Submit button handler - MODIFIED to resolve the Promise
        submitBtn.addEventListener("click", () => {
            const selectedArray = Array.from(selectedItems);
            submitBtn.remove();
            selectionActive = false;

            // Update node appearance
            g.selectAll("g.node").each(function (d) {
                if (selectedItems.has(d.data.name)) {
                    d3.select(this).select("circle")
                        .style("fill", "#ccc");
                    d3.select(this).select("text")
                        .style("fill", "#666")
                        .style("font-weight", "normal");
                }
            });

            // Resolve the Promise with the selected data
            resolve(selectedArray.join("; "));
        });

        // Initial render of the tree
        update(root);

        // Pre-select the 'All' option if it exists
        const allNodeData = root.descendants().find(d => d.data.name === 'All');

        // Only pre-select in multi-selection mode and if 'All' node is found
        if (allNodeData && !isSingleSelection) {
            // Manually set the selection state
            selectedItems.clear();
            nodes.forEach(node => {
                const nodeName = node.data.name;
                // Add all nodes except the root to the selection set
                if (nodeName !== root.data.name) {
                    selectedItems.add(nodeName);
                }
            });

            // Update the visuals for all nodes to reflect the new selection
            updateAllNodeVisuals();

            // Enable the submit button
            submitBtn.disabled = selectedItems.size === 0;
        }

        chat_box.scrollTop = chat_box.scrollHeight;
    });
}