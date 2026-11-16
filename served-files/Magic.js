const KiB = 1024;
const MiB = 1024*KiB;
const GiB = 1024*MiB;

class Magic {
    constructor() {
        this.eventListener = () => {};
    }

    setEventListener(eventListener) {
        this.eventListener = eventListener;
    }

    requestRerun(events) {
        requestUpdate(events);
    }

    disconnect(reason) {
        wsSendObj({
            type: "disconnect",
            reason: reason,
        });
    }

    getRerunCount() {
        return g.reruns;
    }

    waitingRerun() {
        return g.waitingRerun > 0;
    }
}

class MG_Icon extends HTMLElement {
    constructor() {
        super();
    }

    connectedCallback() {
        if (this.hasAttribute("dd-reconnecting")) {
            this.removeAttribute("dd-reconnecting");
            return;
        }

        const iconId = this.getAttribute("mg-icon");
        this.setIcon(iconId);
    }

    setIcon(iconId) {
        const iconName = iconId.split("/")[1];
        if (iconName in g.materialIcons) {
            this.innerHTML = `&#x${g.materialIcons[iconName]};`;
        }
    }
}

const FILE_UPLOADER_DEFAULT_INNER_HTML = `
    <div class="mg-icon-container">
        <mg-icon mg-icon="material/upload"></mg-icon>
    </div>
    <div class="mg-inner-label">
        <p>
            <b>Drag and drop</b> a file here
            or <b>Click</b> to open the file browser
        </p>
    </div>
`;

var magic = new Magic();

var g = {
    ws: null,
    devMode: false,
    nextRequestId: 1,
    // Rerun requests are tracked per fragment: a response is only outdated
    // if a newer request for the same fragment is pending.
    requestFragments: {},              // request id => fragment id
    latestRequestByFragment: {},       // fragment id => newest request id
    lastValidResponseByFragment: {},   // fragment id => outdated valid response
    displayQueue: Promise.resolve(),   // keeps responses displayed in order
    scrollSnapshot: null,              // element id => scroll position, during a rerun display
    sessionId: null,
    uploadMaxSize: null,
    uploadMaxFiles: null,
    reruns: 0,
    waitingRerun: 0,

    coolDown: {},
    preferences: mgCachedPreferences,
};

function getLocation() {
    return {
        href: location.href,
        pathname: location.pathname,
        host: location.host,
        hostname: location.hostname,
        search: location.search,
    }
}

function fadeFragment(fragmentId) {
    const fragChildren = document.querySelectorAll(`.mg_fragment_container[data-mg-fragment-id="${fragmentId}"] > *`);
    if (fragChildren.length) {
        const computedStyle = getComputedStyle(fragChildren[0]);

        for (const child of fragChildren) {
            child.style.setProperty("--opacity", parseFloat(computedStyle.opacity));
        }

        requestAnimationFrame(() => {
            if (g.waitingRerun) {
                for (const child of fragChildren) {
                    child.style.setProperty("--opacity", 0.5);
                    child.style.setProperty("--transition-duration", "0.8s");
                }
            }
        });
    }
}

function newRequestId(fragmentId) {
    const requestId = g.nextRequestId++;
    g.requestFragments[requestId] = fragmentId;
    g.latestRequestByFragment[fragmentId] = requestId;
    return requestId;
}

function requestUpdate(events) {
    const fragmentId = events.length ? (events[0].fragment_id ?? "") : "";
    if (events.length) {
        fadeFragment(fragmentId);
    }

    wsSendObj({
        type: "request_rerun",
        location: getLocation(),
        request_id: newRequestId(fragmentId),
        events,
    });

    g.waitingRerun += 1;
}

function ackInvalidState() {
    wsSendObj({
        type: "ack_invalid_state",
    });
}

function btnClearFileUploader(event) {
    event.stopPropagation();
    event.preventDefault();
    const elem = event.currentTarget.parentElement;
    elem.clear();
}

function sleep(seconds) {
    // Just for testing long running operations
    return new Promise(resolve => setTimeout(resolve, seconds*1000));
}

function decimalPlaces(num) {
    const str = num.toString();

    // handle scientific notation, e.g. 1e-7 or 1.5e+21
    if (str.includes("e") || str.includes("E")) {
        const [, exponent] = str.split(/[eE]/);
        const match = str.match(/\.(\d+)/);
        const decimalsInMantissa = match ? match[1].length : 0;
        return Math.max(0, decimalsInMantissa - Number(exponent));
    }

    const parts = str.split(".");
    return parts.length > 1 ? parts[1].length : 0;
}

async function uplChange(elem, oldValue, newValue) {
    const mgFiles = [];

    let maxFiles = 1;
    if (elem.hasAttribute("data-mg-multiple")) {
        maxFiles = parseInt(elem.getAttribute("dd-max-files"));
    }

    let error = null;
    let errorHTML = "";

    if (newValue.length > maxFiles) {
        error = "TooManyFiles";
        errorHTML =  `
            <dd-button class="mg-clear-button mg-icon-container" onclick="btnClearFileUploader(event)">
                <mg-icon mg-icon="material/cancel"></mg-icon>
            </dd-button>
            <div class="mg-inner-label mg-error">
                <p>
                    Please select up to ${maxFiles} file(s)
                </p>
            </div>
        `;

        newValue = [];
    } else {
        for (const file of newValue) {
            if (!file.supported) {
                if (file.unsupportedReason == "TooBig") {
                    errorMessage = `${file.name} size (${(file.size/MiB).toFixed(0)} MiB) exceedes the maximum file size of ${(g.uploadMaxSize/MiB).toFixed(0)} MiB`;
                } else if (file.unsupportedReason == "InvalidType") {
                    const accept = elem.getAttribute("dd-accept");
                    errorMessage = `${file.name} type (${(file.type || 'application/octet-stream')}) is not one of the supported types: ${accept.split(",").join(", ")}`;
                }

                error = file.unsupportedReason;
                errorHTML = `
                    <dd-button class="mg-clear-button mg-icon-container" onclick="btnClearFileUploader(event)">
                        <mg-icon mg-icon="material/cancel"></mg-icon>
                    </dd-button>
                    <div class="mg-inner-label mg-error">
                        <p>
                            ${errorMessage}
                        </p>
                    </div>
                `;

                newValue = [];
                break;
            }
        }
    }

    elem.continueSpinner = true;
    fadeFragment(elem.getAttribute("data-mg-fragment-id"));

    for (const file of newValue) {
        if (!file.supported) continue;

        const endpoint = `/.Magic/uploaded-files/${g.sessionId}?file_name=${file.name}&type=${file.type}`;
        const response = await fetch(endpoint, {
            method: 'POST',
            headers: {
                'Content-Type': file.type || 'application/octet-stream',
                'Content-Length': file.size,
            },
            body: file.arrayBuffer
        });

        file.arrayBuffer = null; // Free bytes now that the file is stored in the backend

        if (response.ok) {
            const payload = await response.json();
            mgFiles.push({
                id: payload.file_id,
                extension: payload.extension,
                name: file.name,
                last_modified: file.lastModified,
                size: file.size,
                type: file.type,
            });
        } else {
            // Something bad happened while posting a file. We should
            // cancel the whole operation and notify the user.
            elem.clear();
            console.error(`Failed to upload file ${file.name}`);
            break;
        }

        if (!elem.hasAttribute("data-mg-multiple")) {
            break;
        }
    }

    let fileIds = mgFiles.map(mgFile => mgFile.id);
    let fileIdsCSV = fileIds.join(",");
    elem.setAttribute("data-mg-files", fileIdsCSV);

    if (errorHTML) {
        elem.innerHTML = errorHTML;
    } else {
        updateFileUploaderInnerHTML(elem, mgFiles);
    }

    elem.removeAttribute("disabled");

    requestUpdate([{
        type: "change",
        widget_id: elem.getAttribute("data-mg-id"),
        fragment_id: elem.getAttribute("data-mg-fragment-id"),
        new_value: mgFiles,
        error: error,
    }]);
}

function btnClick(event) {
    const elem = event.currentTarget;
    const widgetId = elem.getAttribute("data-mg-id");
    const fragmentId = elem.getAttribute("data-mg-fragment-id");

    if (elem.hasAttribute("data-mg-download")) {
        const a = document.createElement("a");
        a.href = `/.Magic/served-files/.download/${g.sessionId}?request_id=${newRequestId(fragmentId ?? "")}&fragment_id=${encodeURIComponent(fragmentId)}&widget_id=${widgetId}`;
        a.download = elem.getAttribute("data-mg-download");
        a.click();

        fadeFragment(fragmentId);
    } else {
        requestUpdate([{
            type: "click",
            widget_id: widgetId,
            fragment_id: fragmentId,
        }]);
    }
}

function mslChange(oldValue, newValue, elem) {
    if (Array.isArray(newValue) && newValue.length == 0) {
        newValue = null;
    } else if (newValue == "") {
        newValue = null;
    }

    requestUpdate([{
        type: "change",
        widget_id: elem.getAttribute("data-mg-id"),
        fragment_id: elem.getAttribute("data-mg-fragment-id"),
        old_value: oldValue,
        new_value: newValue,
    }]);
}

function cbxAnyChange(groupName) {
    const checked = DD_Checkbox.getCheckedInGroup(groupName);
    const newValue = [];
    for (const c of checked) {
        newValue.push(c.value);
    }

    const group = DD_Checkbox.getGroup(groupName);
    const fragmentId = group.checkboxes[0].getAttribute("data-mg-fragment-id");

    requestUpdate([{
        type: "change",
        widget_id: groupName,
        fragment_id: fragmentId,
        new_value: newValue,
    }]);
}

function radChange(groupName) {
    const group = DD_Radio.getGroup(groupName);
    const fragmentId = group.checkboxes[0].getAttribute("data-mg-fragment-id");

    requestUpdate([{
        type: "change",
        widget_id: groupName,
        fragment_id: fragmentId,
        new_value: DD_Radio.getGroupValue(groupName) ?? null,
    }]);
}

function cybChange(elem, oldValue, newValue) {
    requestUpdate([{
        type: "change",
        widget_id: elem.getAttribute("data-mg-id"),
        fragment_id: elem.getAttribute("data-mg-fragment-id"),
        old_value: oldValue,
        new_value: newValue,
    }]);
}

function isNumber(value) {
    return !isNaN(value);
}

function sendDFChanges(table) {
    if (table.mg_queued_changes.length == 0) return;

    const tableElem = table.element;

    requestUpdate([{
        type: "change",
        widget_id: tableElem.getAttribute("data-mg-id"),
        fragment_id: tableElem.getAttribute("data-mg-fragment-id"),
        changes: table.mg_queued_changes,
    }]);

    table.mg_queued_changes = [];
}

function dfChange(cell) {
    if ("mgIgnoreNextChange" in cell && cell.mgIgnoreNextChange) {
        cell.mgIgnoreNextChange = false;
        return;
    }

    const table = cell.getTable();

    const rowData = cell.getRow().getData();
    const rowIndex = rowData.mg_original_index;
    const columnName = cell.getField();
    const tableElem = table.element;

    const columnConfig = table.mg_column_config[columnName];
    const columnType = columnConfig.type;
    const juliaType = columnConfig.julia_type;
    const decimalSep = tableElem.getAttribute("data-mg-decimal-separator");
    const thousandsSep = tableElem.getAttribute("data-mg-thousands-separator");

    const oldValue = cell.getOldValue();
    let newValue = cell.getValue();
    const actualOldValue = columnType == "Integer" || columnType == "Float" ? rowData[`mg_value[${columnConfig.name}]`] : oldValue;
    let actualNewValue = newValue;

    let ignoreChanges = false;
    let valid = true;

    if ("options" in columnConfig) {
        valid = false;

        for (let option of columnConfig.options) {
            if (option == newValue) {
                valid = true;
            }
        }
    }

    if (columnType == "Integer" || columnType == "Float") {
        if (["", undefined, null].includes(newValue) || !valid) {
            if (columnConfig.required) {
                cell.mgIgnoreNextChange = true;
                cell.setValue(oldValue);
                ignoreChanges = true;
                newValue = oldValue;
                actualNewValue = actualOldValue;
            } else {
                newValue = null;
                actualNewValue = null;
                rowData[`mg_value[${columnConfig.name}]`] = actualNewValue;
            }
        } else if (typeof newValue === "number" && !Number.isNaN(newValue)) {
            actualNewValue = newValue;
            rowData[`mg_value[${columnConfig.name}]`] = actualNewValue;
            newValue = DD_Components.formatNumber(actualNewValue, columnConfig.precision, decimalSep, thousandsSep);
            cell.mgIgnoreNextChange = true;
            cell.setValue(newValue);
        } else if (DD_Components.isValidNumberString(newValue, decimalSep, thousandsSep)) {
            actualNewValue = DD_Components.parseNumber(newValue, decimalSep, thousandsSep);
            actualNewValue = columnType == "Integer" ? Math.round(actualNewValue) : actualNewValue;
            rowData[`mg_value[${columnConfig.name}]`] = actualNewValue;
            newValue = DD_Components.formatNumber(actualNewValue, columnConfig.precision, decimalSep, thousandsSep);

            cell.mgIgnoreNextChange = true;
            cell.setValue(newValue);
        } else if (columnConfig.required) {
            cell.mgIgnoreNextChange = true;
            cell.setValue(oldValue);
            ignoreChanges = true;
            newValue = oldValue;
            actualNewValue = actualOldValue;
        } else {
            cell.setValue(null);
            newValue = null;
            actualNewValue = null;
            rowData[`mg_value[${columnConfig.name}]`] = actualNewValue;
        }
    } else if (columnType == "Bool") {
        if (["", undefined, null].includes(newValue) || !valid) {
            if (columnConfig.required) {
                cell.mgIgnoreNextChange = true;
                cell.setValue(oldValue);
                ignoreChanges = true;
                newValue = oldValue;
                actualNewValue = actualOldValue;
            } else {
                newValue = null;
                actualNewValue = null;
            }
        } else if ([true, false, 0, 1, "0", "1", "true", "false"].includes(newValue)) {
            let val = [true, 1, "1", "true"].includes(newValue);
            if (val !== newValue) {
                cell.mgIgnoreNextChange = true;
                cell.setValue(val);
                newValue = val;
                actualNewValue = val;
            }
        } else if (columnConfig.required) {
            cell.mgIgnoreNextChange = true;
            cell.setValue(oldValue);
            ignoreChanges = true;
            newValue = oldValue;
            actualNewValue = actualOldValue;
        } else {
            cell.mgIgnoreNextChange = true;
            cell.setValue(null);
            newValue = null;
            actualNewValue = null;
        }
    } else if (columnType == "String") {
        if ([undefined, null].includes(newValue) || !valid) {
            if (columnConfig.required) {
                cell.mgIgnoreNextChange = true;
                cell.setValue(oldValue);
                ignoreChanges = true;
                newValue = oldValue;
                actualNewValue = oldValue;
            } else {
                cell.mgIgnoreNextChange = true;
                cell.setValue(null);
                newValue = null;
                actualNewValue = null;
            }
        }
    }

    if (actualNewValue == actualOldValue) {
        return;
    }

    setTimeout(() => {cell.mgIgnoreNextChange = false}, 0);

    if (!ignoreChanges) {
        table.mg_queued_changes.push({
            row_index: rowIndex,
            column_name: columnName,
            new_value: actualNewValue,
        });

        requestAnimationFrame(() => sendDFChanges(table));
    }
}

function inpInput(event) {
    const newValue = event.currentTarget.value;
    const id = event.currentTarget.parentElement.parentElement.getAttribute("data-mg-id");
    const fragmentId = event.currentTarget.parentElement.parentElement.getAttribute("data-mg-fragment-id");

    requestUpdate([{
        type: "change",
        widget_id: id,
        fragment_id: fragmentId,
        new_value: newValue,
    }]);
}

function inpChange(elem, oldValue, newValue) {
    const id = elem.getAttribute("data-mg-id");
    const fragmentId = elem.getAttribute("data-mg-fragment-id");

    requestUpdate([{
        type: "change",
        widget_id: id,
        fragment_id: fragmentId,
        new_value: elem.input.value == "" ? null : newValue,
    }]);
}

function sldChange(elem, oldValue, newValue) {
    const id = elem.getAttribute("data-mg-id");
    const fragmentId = elem.getAttribute("data-mg-fragment-id");

    requestUpdate([{
        type: "change",
        widget_id: id,
        fragment_id: fragmentId,
        new_value: newValue,
    }]);
}

function clrChange(event) {
    const newValue = event.currentTarget.value;
    const id = event.currentTarget.getAttribute("data-mg-id");
    const fragmentId = event.currentTarget.getAttribute("data-mg-fragment-id");

    requestUpdate([{
        type: "change",
        widget_id: id,
        fragment_id: fragmentId,
        new_value: newValue,
    }]);
}

function codeChange(event) {
    // TODO
}

function applyCSS(elem, css) {
    for (const [key, value] of Object.entries(css)) {
        if (key.startsWith("--")) {
            elem.style.setProperty(key, value);
        } else {
            elem.style[key] = value;
        }
    }
}

function applyAttributes(elem, attributes) {
    for (const [key, value] of Object.entries(attributes)) {
        elem.setAttribute(key, value);
    }
}

function coalesce(...args) {
    for (const arg of args) {
        if (arg !== null && arg !== undefined) {
            return arg;
        }
    }
    return null;
}

function getTabulatorColumnNumber(table, columnName) {
    const columns = table.getColumns();
    for (const [index, column] of columns.entries()) {
        if (column.getField() == columnName) {
            return index;
        }
    }
    return null;
}

function getTabulatorColumn(table, columnName) {
    const columns = table.getColumns();
    const index = getTabulatorColumnNumber(table, columnName);
    if (index != null) {
        return columns[index];
    }
    return null;
}

function getMagicFileIds(fileUploader) {
    return fileUploader.dataset.mgFiles.split(",");
}

function updateFileUploaderInnerHTML(elem, mgFiles) {
    if (mgFiles.length) {
        let fileNamesCSV = mgFiles[0].name;

        for (let i = 1; i < mgFiles.length; ++i) {
            if (i >= 4-1) {
                const remaining = mgFiles.length - i;
                fileNamesCSV += ` and ${remaining} more`;
                break;
            }
            fileNamesCSV += ", " + mgFiles[i].name;
        }

        elem.innerHTML = `
            <dd-button class="mg-clear-button mg-icon-container" onclick="btnClearFileUploader(event)">
                <mg-icon mg-icon="material/cancel"></mg-icon>
            </dd-button>
            <div class="mg-inner-label">
                <p>
                    Selected files (${mgFiles.length}): <br/>
                    ${fileNamesCSV}
                </p>
            </div>
        `;
    } else {
        elem.innerHTML = FILE_UPLOADER_DEFAULT_INNER_HTML;
    }
}

// Generated by Claude
function stableStringify(value) {
    if (value === null || typeof value !== "object") {
        return JSON.stringify(value);
    }
    if (Array.isArray(value)) {
        return "[" + value.map(stableStringify).join(",") + "]";
    }
    const keys = Object.keys(value).sort();
    return (
        "{" +
        keys.map((k) => JSON.stringify(k) + ":" + stableStringify(value[k])).join(",") +
        "}"
    );
}

// Generated by Claude
function quickHash(obj) {
    const str = stableStringify(obj);
    let h = 5381;
    for (let i = 0; i < str.length; i++) {
        h = ((h * 33) ^ str.charCodeAt(i)) >>> 0;
    }
    return h.toString(16);
}

function createCode(code, css, showLineNumbers) {
    const elem = document.createElement("div");
    elem.classList.add("mg-code");

    applyCSS(elem, css);

    const textarea = document.createElement("textarea");
    elem.appendChild(textarea);

    requestAnimationFrame(() => {
        const theme = document.body.classList.contains("mg-theme-dark") ? "dracula" : "default";

        const cm = CodeMirror.fromTextArea(textarea, {
            mode: "julia",
            theme: theme,
            viewportMargin: Infinity,
            lineNumbers: showLineNumbers,
            readOnly: true,
            indentWithTabs: false,
            indentUnit: 4,
            extraKeys: {
                Tab: function(cm) {
                    const spaces = Array(cm.getOption("indentUnit") + 1).join(" ");
                    cm.replaceSelection(spaces, "end");
                }
            }
        });

        cm.on("change", codeChange);
        cm.setValue(code);
    });

    return elem;
}

// Height of a closed expander: its label plus the expander's own padding and
// border, since every element uses box-sizing: border-box.
function getClosedExpanderHeight(expander) {
    const label = expander.querySelector(".mg-expander-label");
    const style = getComputedStyle(expander);
    const extra = parseFloat(style.paddingTop) + parseFloat(style.paddingBottom) +
                  parseFloat(style.borderTopWidth) + parseFloat(style.borderBottomWidth);
    return `${label.getBoundingClientRect().height + extra}px`;
}

function setExpanderChevron(expander, expanded) {
    const icon = expander.querySelector(".mg-expander-chevron");
    if (!icon) {
        return;
    }

    // The attribute is what the icon shows when it is (re)connected
    const iconId = expanded ? "material/keyboard_arrow_down" : "material/keyboard_arrow_right";
    icon.setAttribute("mg-icon", iconId);
    if (icon.setIcon) {
        icon.setIcon(iconId);
    }
}

function createAppElement(parent, props, fragmentId) {
    let newElements = [];

    if (props.type == "html") {
        const hash = quickHash(props.tag + props.inner_html + parent.getAttribute("data-mg-id") + parent.children.length);
        let elem = document.querySelector(`[data-mg-id="${hash}"]`);

        if (!elem) {
            elem = document.createElement(props.tag);
            elem.setAttribute("data-mg-id", hash);
            elem.setAttribute("data-mg-creation", performance.now());
            elem.style.setProperty("--element-age", "0s");

            applyCSS(elem, props.css);
            applyAttributes(elem, props.attributes);

            elem.innerHTML = props.inner_html;

            if (elem.classList.contains("mg-markdown")) {
                const codes = elem.querySelectorAll("pre");
                for (let code of codes) {
                    const cd = code.querySelector("code");
                    if (cd) {
                        const content = cd.innerHTML.replaceAll("<br/>", "\n").replaceAll("<br>", "\n").replaceAll("&gt;", ">").trim()
                        const elem = createCode(content, {}, false);
                        code.parentElement.insertBefore(elem, code);
                        code.remove();
                    }
                }
            }
        } else {
            const creation = parseInt(elem.getAttribute("data-mg-creation"));
            const age = (performance.now() - creation) / 1000;
            elem.style.setProperty("--element-age", `${age}s`);

            if (elem.classList.contains("mg-progress-bar")) {
                let left = elem.querySelector(".left-bar");
                const computedStyle = getComputedStyle(left);
                const pct = (left.getBoundingClientRect().width / elem.getBoundingClientRect().width) * 100;
                elem.style.setProperty("--progress", `${pct}%`);
            }

            requestAnimationFrame(() =>
                requestAnimationFrame(() =>
                    applyCSS(elem, props.css)
                )
            );
        }

        newElements.push(elem);
    } else if (props.type == "container") {
        let tagName = "div";
        if ("href" in props.attributes) {
            tagName = "a";
        }

        const elem = document.createElement(tagName);
        let oldElem = null;

        elem.setAttribute("data-mg-id", props.id);
        applyCSS(elem, props.css);
        applyAttributes(elem, props.attributes);

        if (props.is_fragment_container) {
            elem.classList.add("mg_fragment_container");
            fragmentId = props.fragment_id;
        }

        // Main area
        //-------------
        if (elem.classList.contains("mg-page-main-area-wrapper")) {
            elem.addEventListener("scroll", (event) => {
                const topBar = event.target.querySelector(".mg-page-top-bar");
                if (topBar) {
                    if (elem.scrollTop > 0) {
                        topBar.classList.add("mg-shadow");
                    } else {
                        topBar.classList.remove("mg-shadow");
                    }
                }
            });
        }

        // Sidebar
        //---------
        if (elem.classList.contains("mg-sidebar")) {
            let state = elem.classList.contains("mg-show") ? "open" : "closed";
            oldElem = document.querySelector(`.mg-sidebar[data-mg-id="${props.id}"]`);

            if (oldElem) {
                if (oldElem.classList.contains("mg-show")) {
                    state = "open";
                } else {
                    state = "closed";
                }
            }

            MG_SetSidebarState(elem, state);
            requestAnimationFrame(() => MG_SetSidebarState(elem, state));
        }

        // Dialog
        //---------
        if (elem.classList.contains("mg-dialog")) {
            DD_Popup.closeAll();
            const popupContainer = document.querySelector("dd-popup-container");
            DD_RemoveChildren(popupContainer);

            const popup = document.createElement("dd-popup");
            const popupId = props.id + "-dialog";
            popup.setAttribute("data-mg-id", popupId);
            popupContainer.appendChild(popup);
            parent = popup;
            requestAnimationFrame(() => DD_Popup.show(`[data-mg-id="${popupId}"]`));
        }

        // Expander label
        //------------------
        if (elem.classList.contains("mg-expander-label")) {
            elem.onclick = (event) => {
                // A click on a link in the label follows the link without
                // expanding or collapsing the expander.
                if (event.target.closest("a")) {
                    return;
                }

                parent.classList.toggle("mg-expanded");
                const expanded = parent.classList.contains("mg-expanded");
                setExpanderChevron(parent, expanded);

                // Start from the current height in pixels, since "auto" can't
                // be animated
                parent.style.setProperty("--expander-height", getComputedStyle(parent).height);

                requestAnimationFrame(() => {
                    if (expanded) {
                        parent.style.setProperty("--expander-height", `${parent.scrollHeight}px`);
                    } else {
                        parent.style.setProperty("--expander-height", getClosedExpanderHeight(parent));
                    }
                });
            }
        }

        // Expander
        //--------------
        if (elem.classList.contains("mg-expander")) {
            // The state is decided now, and the expanded class set right
            // away, so a rerun before the next frame (or in a background tab,
            // where frames are paused) still finds the right state on this
            // element. Ids are positions in the layout, so the old element at
            // this id can be something else when the page's structure changed.
            let expanded = null;
            oldElem = document.querySelector(`[data-mg-id="${props.id}"]`);

            if (oldElem && oldElem.classList.contains("mg-expander") && oldElem.querySelector(".mg-expander-chevron")) {
                expanded = oldElem.classList.contains("mg-expanded");
                oldElem.querySelector(".mg-expander-chevron").setAttribute("dd-reconnecting", "");
            } else {
                const labelProps = props.children.find((child) => child.attributes && "data-mg-initial-state" in child.attributes);
                expanded = !labelProps || labelProps.attributes["data-mg-initial-state"] != "closed";
            }

            if (expanded) {
                elem.classList.add("mg-expanded");
                elem.style.setProperty("--expander-height", "auto");
            }

            // The closed height depends on the label's size, which is only
            // known once it is laid out, and can change later: when fonts
            // load, when the label wraps, or when the expander goes from
            // hidden to visible. Resize observations are delivered after
            // layout and before paint, so the closed height is right in the
            // first frame shown.
            const resizeObserver = new ResizeObserver(() => {
                if (!elem.classList.contains("mg-expanded")) {
                    elem.style.setProperty("--expander-height", getClosedExpanderHeight(elem));
                }
            });

            // Children are created right after this element, so the label
            // exists by the time this microtask runs. A frame callback would
            // also work, but frames are paused in background tabs.
            queueMicrotask(() => {
                const label = elem.querySelector(".mg-expander-label");
                if (label) {
                    resizeObserver.observe(label);
                    setExpanderChevron(elem, elem.classList.contains("mg-expanded"));
                }
            });

            elem.addEventListener('transitionend', (event) => {
                const el = event.target;

                if (event.propertyName == "height" && el.classList.contains("mg-expanded")) {
                    el.style.setProperty("--expander-height", `auto`);
                }
            });
        }

        newElements.push(elem);
    } else if (props.type == "button") {
        let elem = document.querySelector(`[data-mg-id="${props.id}"]`);

        if (!elem) {
            elem = document.createElement("dd-button");

            applyCSS(elem, props.css);

            let iconHTML = "";
            if (props.icon) iconHTML = `<mg-icon mg-icon="${props.icon}"></mg-icon>`;

            elem.innerHTML = `${iconHTML} ${props.label}`;

            if (props.style == "close_dialog") {
                elem.classList.add("dd-x");
            } else {
                elem.classList.add("mg-button");
            }

            if (props.style) {
                elem.classList.add(`mg-button-style-${props.style}`);
            }

            elem.setAttribute("data-mg-container-id", props.container_id);
            elem.setAttribute("data-mg-local-id", props.local_id);
            elem.setAttribute("data-mg-id", props.id);

            if (props.download_name) {
                elem.setAttribute("data-mg-download", props.download_name);
            }

            elem.addEventListener("click", btnClick);
        } else {
            if (props.download_name) {
                elem.setAttribute("data-mg-download", props.download_name);
            }

            elem.setAttribute("dd-reconnecting", "");
            if (DD_Components.isFocused(elem)) {
                requestAnimationFrame(()=>{
                    elem.focus();
                });
            }
        }

        newElements.push(elem);
    } else if (props.type == "text") {
        const elem = document.createElement("p");
        elem.innerText = props.text;
        newElements.push(elem);
    } else if (props.type == "text_input") {
        let elem = document.querySelector(`[data-mg-id="${props.id}"]`);

        if (!elem) {
            elem = document.createElement("dd-input");
            elem.classList.add("mg-text-input");
            applyCSS(elem, props.css);

            elem.setAttribute("data-mg-id", props.id);

            if (props.value != null) {
                elem.setAttribute("value", props.value);
            }

            elem.setAttribute("placeholder", props.placeholder);

            elem.setAttribute("dd-onchange", "inpChange(event)");
        } else {
            elem.setAttribute("dd-reconnecting", "");

            if (props.value && elem.input.value != props.value) {
                elem.setAttribute("value", props.value);
            } else if (!props.value && elem.input.value) {
                elem.setAttribute("value", "");
            }

            if (DD_Components.isFocused(elem.input)) {
                requestAnimationFrame(()=>{
                    elem.input.focus();
                });
            }
        }

        newElements.push(elem);
    } else if (props.type == "number_input") {
        let elem = document.querySelector(`[data-mg-id="${props.id}"]`);

        if (!elem) {
            elem = document.createElement("dd-input");
            applyCSS(elem, props.css);
            elem.setAttribute("type", "number");
            elem.setAttribute("dd-decimal-separator", props.decimal_separator);
            elem.setAttribute("dd-thousands-separator", props.thousands_separator);
            elem.setAttribute("dd-precision", props.precision);
            elem.setAttribute("dd-step", props.step);
            if (props.min != null) elem.setAttribute("dd-min", props.min);
            if (props.max != null) elem.setAttribute("dd-max", props.max);
            elem.classList.add("mg-text-input");

            elem.setAttribute("data-mg-id", props.id);

            if (props.value != null) {
                elem.setAttribute("value", props.value);
            }

            elem.setAttribute("placeholder", props.placeholder);

            elem.setAttribute("dd-onchange", "inpChange(event)");
        } else {
            elem.setAttribute("dd-reconnecting", "");

            if (props.value && elem.value != props.value) {
                elem.setAttribute("value", props.value);
            } else if (!props.value && elem.input.value) {
                elem.setAttribute("value", "");
            }

            if (DD_Components.isFocused(elem.input)) {
                requestAnimationFrame(()=>{
                    elem.input.focus();
                });
            }
        }

        newElements.push(elem);

    } else if (props.type == "slider") {
        let elem = document.querySelector(`[data-mg-id="${props.id}"]`);

        if (!elem) {
            elem = document.createElement("dd-slider");
            applyCSS(elem, props.css);

            elem.setAttribute("dd-decimal-separator", props.decimal_separator);
            elem.setAttribute("dd-thousands-separator", props.thousands_separator);
            elem.setAttribute("dd-precision", props.precision);

            elem.setAttribute("dd-min", props.min);
            elem.setAttribute("dd-max", props.max);

            if (props.step != null) {
                elem.setAttribute("dd-step", props.step);
            }

            elem.setAttribute("data-mg-id", props.id);

            elem.classList.add("mg-slider");

            if (props.value != null) {
                elem.setAttribute("value", props.value);
            }

            elem.setAttribute("placeholder", props.placeholder);

            elem.setAttribute("dd-onchange", "sldChange(event)");
        } else {
            elem.setAttribute("dd-reconnecting", "");

            if (props.value && elem.value != props.value) {
                elem.value = props.value;
            }
        }

        newElements.push(elem);
    } else if (props.type == "selectbox") {
        let inpElem = document.querySelector(`dd-input[data-mg-id="${props.id}"]`);
        let slcElem = document.querySelector(`dd-select[data-mg-id="${props.id}"]`);

        if (!inpElem) {
            inpElem = document.createElement("dd-input");
            inpElem.classList.add("mg-selectbox");
            applyCSS(inpElem, props.css);

            slcElem = document.createElement("dd-select");
            slcElem.classList.add("mg-selectbox");

            if (props["multiple"]) {
                slcElem.setAttribute("dd-multiple", "");
            }

            slcElem.setAttribute("dd-placeholder", props["placeholder"]);
            slcElem.setAttribute("dd-onchange", "mslChange()");

            slcElem.setAttribute("dd-width", "anchor");
            slcElem.setAttribute("data-mg-container-id", props.container_id);
            slcElem.setAttribute("data-mg-local-id", props.local_id);
            slcElem.setAttribute("data-mg-id", props.id);

            for (const op of props.options) {
                const optElem = document.createElement("dd-option");
                optElem.setAttribute("value", op);
                optElem.setAttribute("dd-text", op);
                slcElem.appendChild(optElem);
            }
        }

        if (props.value != null) {
            if (!props.multiple) {
                let repr = `${props.value}`;
                requestAnimationFrame(() => slcElem.setValue(repr, {silent: true}));
            } else {
                let repr = [];
                for (let val of props.value) {
                    repr.push(`${val}`);
                }
                requestAnimationFrame(() => slcElem.setValue(repr, {silent: true}));
            }
        }

        newElements.push(inpElem);
        newElements.push(slcElem);
    } else if (props.type == "color_picker") {
        let elem = document.querySelector(`[data-mg-id="${props.id}"]`);

        if (!elem) {
            elem = document.createElement("input");
            elem.setAttribute("type", "color");
            elem.setAttribute("onchange", "clrChange(event)");
            elem.setAttribute("data-mg-container-id", props.container_id);
            elem.setAttribute("data-mg-local-id", props.local_id);
            elem.setAttribute("data-mg-id", props.id);
            elem.setAttribute("value", props.value); // color_picker must always be initialized with a value

            applyCSS(elem, props.css)
        } else {
            elem.value = props.value;
        }

        newElements.push(elem);
    } else if (props.type == "checkboxes") {
        const cbxGroup = DD_Checkbox.getGroup(props.id);

        if (!cbxGroup) {
            for (const op of props.options) {
                const elem = document.createElement("dd-checkbox");
                elem.classList.add("mg-checkbox");
                elem.setAttribute("dd-group", props.id);
                elem.setAttribute("dd-onanychange", "cbxAnyChange()");

                elem.innerText = op;
                elem.value = op;

                if (!props.multiple) {
                    if (props.value) {
                        elem.setAttribute("checked", "");
                    }
                } else {
                    if (props.value.includes(op)) {
                        elem.setAttribute("checked", "");
                    } else {
                        elem.removeAttribute("checked");
                    }
                }

                newElements.push(elem);
            }
        } else {
            newElements = cbxGroup.checkboxes;

            let stringValues = [];
            if (props.multiple) {
                for (let val of props.value) {
                    stringValues.push(`${val}`);
                }
            }

            for (const elem of newElements) {
                elem.setAttribute("dd-reconnecting", "");
                elem.setAttribute("dd-silent", "");

                if (props.multiple) {
                    if (stringValues.includes(elem.value)) {
                        elem.setAttribute("checked", "");
                    } else {
                        elem.removeAttribute("checked", "");
                    }
                } else {
                    if (props.value) {
                        elem.setAttribute("checked", "");
                    } else {
                        elem.removeAttribute("checked", "");
                    }
                }
            }

            requestAnimationFrame(() => {
                for (const elem of newElements) {
                    elem.removeAttribute("dd-silent");
                }
            });
        }

    } else if (props.type == "radio") {
        const group = DD_Radio.getGroup(props.id);

        if (!group) {
            for (const op of props.options) {
                const elem = document.createElement("dd-radio");
                elem.classList.add("mg-radio");
                elem.setAttribute("dd-group", props.id);

                elem.innerText = op;
                elem.value = `${op}`;

                if (props.allow_nothing) {
                    elem.setAttribute("dd-allow-deselect", "");
                }

                if (op == props.options[0]) {
                    elem.setAttribute("dd-onanychange", "radChange()");
                }

                newElements.push(elem);
            }
        } else {
            const elems = document.querySelectorAll(`dd-radio[dd-group="${props.id}"]`);
            newElements = Array.from(elems);
            for (const elem of elems) {
                elem.setAttribute("dd-reconnecting", "");
            }
        }

        requestAnimationFrame(() => {
            if (props.value === null) {
                DD_Radio.uncheckAllInGroup(props.id, {silent: true});
            } else {
                DD_Radio.selectInGroup(props.id, `${props.value}`, {silent: true});
            }
        })
    } else if (props.type == "cycle_button") {
        let elem = document.querySelector(`[data-mg-id="${props.id}"]`);

        if (!elem) {
            elem = document.createElement("dd-cycle-button");
            elem.classList.add("mg-button");
            elem.classList.add(`mg-button-style-${props.style}`);
            elem.classList.add("mg-cycle-button");
            applyCSS(elem, props.css);

            elem.setAttribute("data-mg-container-id", props.container_id);
            elem.setAttribute("data-mg-local-id", props.local_id);
            elem.setAttribute("data-mg-id", props.id);
            elem.setAttribute("value", `${props.value}`);
            elem.setAttribute("dd-onchange", "cybChange()");

            for (let i = 0; i < props.options.length; ++i) {
                const optElem = document.createElement("dd-option");
                optElem.setAttribute("value", `${props.options[i]}`);
                optElem.setAttribute("dd-text", props.labels[i]);
                elem.appendChild(optElem);
            }
        } else {
            elem.setAttribute("dd-reconnecting", "");
            elem.setAttribute("value", `${props.value}`);
            elem.value = `${props.value}`;

            if (DD_Components.isFocused(elem)) {
                requestAnimationFrame(()=>{
                    elem.focus();
                });
            }
        }

        newElements.push(elem);
    } else if (props.type == "image") {
        let elem = document.querySelector(`[data-mg-id="${props.id}"]`);

        if (!elem) {
            // elem = document.createElement("img");
            elem = props.img;

            elem.classList.add("mg-image");
            //elem.setAttribute("src", props.uri);
            if (props.width) elem.setAttribute("width", props.width);
            if (props.height) elem.setAttribute("height", props.height);
            elem.setAttribute("data-mg-id", props.id);
            applyCSS(elem, props.css);
        }

        newElements.push(elem);
    } else if (props.type == "dataframe") {
        // NOTE: KNOWN ISSUE -- When enter is pressed on a non-editable cell,
        // tabulator errors out. I don't know why, but it hasn't caused any
        // major issue that I know of.

        let elem = document.querySelector(`[data-mg-id="${props.id}"]`);

        if (!elem) {
            elem = document.createElement("div");

            elem.setAttribute("data-mg-container-id", props.container_id);
            elem.setAttribute("data-mg-local-id", props.local_id);
            elem.setAttribute("data-mg-id", props.id);
            applyCSS(elem, props.css);

            elem.classList.add("mg-dataframe");

            const lining = document.createElement("div");
            lining.classList.add("mg-dataframe-lining");
            lining.setAttribute("data-mg-container-id", props.container_id);
            lining.setAttribute("data-mg-local-id", props.local_id);
            lining.setAttribute("data-mg-id", props.id);
            lining.setAttribute("data-mg-fragment-id", fragmentId);
            lining.setAttribute("data-mg-decimal-separator", props.decimal_separator);
            lining.setAttribute("data-mg-thousands-separator", props.thousands_separator);
            elem.appendChild(lining);

            for (const [i, row] of props.initial_value.entries()) {
                row.mg_original_index = i+1;

                for (let columnName in props.column_config) {
                    const columnConfig = props.column_config[columnName];
                    if (columnConfig.type == "Integer" || columnConfig.type == "Float") {
                        row[`mg_value[${columnConfig["name"]}]`] = row[columnConfig["name"]];
                    }
                }
            }

            let columns = [];

            if (("initial_value" in props) && props.initial_value.length) {
                for (const columnName of Object.keys(props.initial_value[0])) {
                    if (columnName == "mg_original_index") continue;
                    if (columnName.startsWith("mg_value[")) continue;

                    let columnOptions = {
                        field: columnName,
                        title: columnName,
                        editor: null,
                    }

                    if (columnName in props.column_config) {
                        const config = props.column_config[columnName];
                        columnOptions = {
                            field: columnName,
                            title: columnName,
                        }

                        if (config.type == "Integer" || config.type == "Float") {
                            columnOptions.hozAlign = "right";
                        } else if (config.type == "Bool") {
                            columnOptions.formatter = "tickCross";
                            columnOptions.formatterParams = {
                                allowEmpty: true,
                            }
                            columnOptions.hozAlign = "center";
                        }

                        if (config.editable) {
                            columnOptions.editor = "input";
                            if ("options" in config) {
                                columnOptions.editor = "list";
                                columnOptions.editorParams = {
                                    values: config.options,
                                    autocomplete: true,
                                    listOnEmpty: true,
                                };
                            } else if (config.type == "Bool") {
                                columnOptions.cellClick = function(e, cell) {
                                    cell.setValue(!cell.getValue());
                                };
                            }

                            if (config.type == "Integer" || config.type == "Float") {
                                columnOptions.sorter = "number";

                                if (!("options" in config)) {
                                    columnOptions.cellEditing = function(cell) {
                                        const columnName = cell.getField();
                                        const rowData = cell.getRow().getData();

                                        // fires as soon as an editor is opened for a cell
                                        setTimeout(() => {
                                            let input = cell.getElement().querySelector("input, textarea");
                                            if (input) {
                                                let value = rowData[`mg_value[${columnName}]`];
                                                if (value == null) return;
                                                input.value = DD_Components.formatNumber(value, decimalPlaces(value), props.decimal_separator, '');
                                                input.focus();
                                            }
                                        }, 0);
                                    };
                                }
                            }

                            columnOptions.cellEdited = dfChange;
                            columnOptions.cellEditCancelled = dfChange;
                        }
                    }

                    columns.push(columnOptions);
                }

                for (let entry of props.initial_value) {
                    for (let columnName in props.column_config) {
                        const columnConfig = props.column_config[columnName];
                        if (columnConfig.type == "Integer" || columnConfig.type == "Float") {
                            entry[columnConfig["name"]] = DD_Components.formatNumber(entry[columnConfig["name"]], columnConfig["precision"], props.decimal_separator, props.thousands_separator);
                        }
                    }
                }
            }

            const table = new Tabulator(lining, {
                data: props.initial_value,
                columns,
                layout: "fitData",
                selectableRange: true,
                selectableRangeAutoFocus: false,

                // NOTE: This activates Tabular.js handler for Delete/Backspace keydown
                // event, but it turns out that it is not good because it deletes
                // read-only cells too, and it also deletes the entire cell content
                // when the user is editing a specific cell, which is really bad UX.
                // selectableRangeClearCells: true,
                selectableRange: 1,
                clipboard: true,
                clipboardPasteParser:"range",

                // NOTE: Unfortunately, we need to implement our own clipboard
                // paste action to prevent read-only cells from being edited.
                clipboardPasteAction: function(clipboardData) {
                    // Generated by Claude
                    const range = table.getRanges()?.[0];
                    if (!range) return;

                    const structuredCells = range.getStructuredCells(); // guaranteed rows x columns grid
                    const flatRangeCells = structuredCells.flat();

                    const allPastedValues = clipboardData.flatMap(row => Object.values(row));
                    const isSingleValue = allPastedValues.length === 1 || new Set(allPastedValues).size === 1;
                    const isMultiCellRange = flatRangeCells.length > 1;

                    if (isSingleValue && isMultiCellRange) {
                        const value = allPastedValues[0];

                        flatRangeCells.forEach(cell => {
                            if (cell.getColumn().getDefinition().editor) {
                                cell.setValue(value);
                            }
                        });

                        return;
                    }

                    // original behavior: paste a range of values starting from the top-left cell
                    const startCell = structuredCells[0][0];
                    const startRow = startCell.getRow().getPosition();
                    const rows = table.getRows();

                    clipboardData.forEach((pasteRow, rowOffset) => {
                        const row = rows[startRow + rowOffset - 1];
                        if (!row) return;

                        for (const [columnName, value] of Object.entries(pasteRow)) {
                            const column = getTabulatorColumn(table, columnName);
                            if (column.getDefinition().editor) {
                                const cell = row.getCell(column.getField());
                                if (!cell) return;
                                cell.setValue(value);
                            }
                        }
                    });
                },

                height: props.css["height"] != "initial" ? props.css["height"] : undefined,
                maxHeight: props.css["max-height"] != "initial" ? props.css["max-height"] : undefined,
                columnDefaults:{
                    headerSort: false,
                    editor: null,
                    resizable: "header",
                },
                editTriggerEvent:"dblclick"
            });

            table.on("rangeChanged", function(range) {
                // setTimeout(() => {
                //     const cell = range.getCells()[0][0];
                //     if (cell) {
                //         cell.getElement().focus();
                //     }
                // }, 0);
            });

            table.mg_column_config = props.column_config;
            table.mg_queued_changes = [];

            // Handle Delete/Backspace
            //---------------------------------------
            lining.addEventListener("keydown", async function(e) {
                if (document.activeElement.tagName == "INPUT") {
                    return;
                }

                if (e.key === "Delete" || e.key === "Backspace") {
                    let ranges = table.getRanges();

                    ranges.forEach(range => {
                        range.getCells().forEach(cells => {
                            cells.forEach(cell => {
                                const table = cell.getTable();
                                const columnName = cell.getField();
                                const columnConfig = table.mg_column_config[columnName];

                                if (columnConfig.editable) {
                                    cell.setValue(null);
                                }
                            });
                        });
                    });

                    e.preventDefault();
                } else if (e.key.length === 1 && !e.ctrlKey && !e.metaKey && !e.altKey) {
                    // Generated by Claude:
                    // Start editing a single selected cell when the user types a printable character
                    let ranges = table.getRanges();

                    if (ranges.length === 1) {
                        let allCells = ranges[0].getCells().flat();

                        if (allCells.length === 1) {
                            let cell = allCells[0];

                            const table = cell.getTable();
                            const columnName = cell.getField();
                            const columnConfig = table.mg_column_config[columnName];

                            if (columnConfig.editable) {
                                e.preventDefault();
                                cell.edit(true);

                                // Some Tabulator editors focus/select their input on a setTimeout(0),
                                // so wait a tick before overwriting the value, or this gets overridden
                                setTimeout(() => {
                                    let input = cell.getElement().querySelector("input, textarea");
                                    if (input) {
                                        input.value = e.key;
                                        input.focus();
                                    }
                                }, 0);
                            }
                        }
                    }
                } else if ((e.ctrlKey || e.metaKey) && e.key === "c") {
                    const ranges = table.getRanges();
                    if (!ranges.length) return;

                    const range = ranges[0];
                    const structuredCells = range.getStructuredCells(); // rows x columns

                    const text = structuredCells.map(rowCells => {
                        return rowCells.map(cell => {
                            const columnName = cell.getField();
                            const columnConfig = table.mg_column_config[columnName];
                            const rowData = cell.getRow().getData();

                            if (columnConfig.type == "Integer" || columnConfig.type == "Float") {
                                let value = rowData[`mg_value[${columnName}]`];
                                if (value == null) {
                                    return "";
                                }
                                return DD_Components.formatNumber(value, decimalPlaces(value), props.decimal_separator, '');
                            } else {
                                return cell.getValue();
                            }
                        }).join("\t");
                    }).join("\n");

                    navigator.clipboard.writeText(text);
                    e.preventDefault();
                } else if ((e.ctrlKey || e.metaKey) && e.key === "a") {
                    e.preventDefault();

                    const rows = table.getRows();
                    if (!rows.length) return;

                    const lastRow = rows[rows.length - 1];

                    // force the last row to actually render before we reference its cells
                    await table.scrollToRow(lastRow, "bottom", true);

                    const firstRowCells = rows[0].getCells();
                    const lastRowCells = lastRow.getCells();

                    const topLeft = firstRowCells[0];
                    const bottomRight = lastRowCells[lastRowCells.length - 1];

                    table.addRange(topLeft, bottomRight);
                }
            });

            setTimeout(()=> document.activeElement.blur(), 0);
        } else {
            const scrollY = elem.querySelector(".tabulator-tableholder").scrollTop;

            let refocus = null;
            if (elem.contains(document.activeElement)) {
                refocus = document.activeElement;
            }

            requestAnimationFrame(() => {
                elem.querySelector(".tabulator-tableholder").scrollTop = scrollY;
                if (refocus) refocus.focus();
            });
        }

        newElements.push(elem);
    } else if (props.type == "file_uploader") {
        let elem = document.querySelector(`[data-mg-id="${props.id}"]`);

        if (!elem) {
            elem = document.createElement("dd-file-uploader");

            elem.setAttribute("data-mg-container-id", props.container_id);
            elem.setAttribute("data-mg-local-id", props.local_id);
            elem.setAttribute("data-mg-id", props.id);
            elem.setAttribute("dd-max-size", props.max_file_size);
            if (props.multiple) {
                elem.setAttribute("data-mg-multiple", "");
                elem.setAttribute("dd-max-files", props.max_files);
            }
            elem.setAttribute("dd-onchange", "uplChange()");
            elem.classList.add("mg-file-uploader");
            if (props.types.length) {
                elem.setAttribute("dd-accept", props.types.join(","));
            }

            applyCSS(elem, props.css);

            elem.defaultInnerHTML = FILE_UPLOADER_DEFAULT_INNER_HTML;
        } else {
            elem.setAttribute("dd-reconnecting", "");
            if (DD_Components.isFocused(elem)) {
                requestAnimationFrame(()=>{
                    elem.focus();
                });
            }
        }

        let mgFiles = [];

        if (props.value) {
            if (Array.isArray(props.value)) {
                mgFiles = props.value;
            } else {
                mgFiles = [props.value];
            }
        }

        let fileIds = mgFiles.map(mgFile => mgFile.id);
        let fileIdsCSV = fileIds.join(",");
        elem.setAttribute("data-mg-files", fileIdsCSV);

        if (!props.error) {
            updateFileUploaderInnerHTML(elem, mgFiles);
        }

        newElements.push(elem);
    } else if (props.type == "code") {
        const elem = createCode(props.initial_value, props.css, props.show_line_numbers);
        newElements.push(elem);
    } else {
        console.error(`Unknown element type '${props.type}'`);
    }

    if (newElements.length) {
        for (const elem of newElements) {
            parent.appendChild(elem);
            elem.setAttribute("data-mg-fragment-id", fragmentId);
        }

        if (props.type == "container") {
            for (const child of props.children) {
                createAppElement(newElements[0], child, fragmentId);
            }

            // Scroll position
            //----------------
            // Saved by displayRerunResponse before the rerun started moving
            // elements: by now the old element may have lost its scrollbar.
            // A spacer keeps the new element tall enough to scroll back while
            // expander heights and deferred CSS settle over the next frames.
            const saved = g.scrollSnapshot ? g.scrollSnapshot.get(props.id) : undefined;
            if (saved) {
                const elem = newElements[0];
                const spacer = document.createElement("div");
                spacer.style.width = "1px";
                spacer.style.minHeight = `${saved.height}px`;
                elem.appendChild(spacer);

                requestAnimationFrame(() => {
                    elem.scrollTop = saved.top;
                    elem.scrollLeft = saved.left;
                    requestAnimationFrame(() => {
                        spacer.remove();
                        elem.scrollTop = saved.top;
                        elem.scrollLeft = saved.left;
                    });
                });
            }
        }

        return newElements[0];
    } else {
        return null;
    }
}

function wsSendObj(obj) {
    if (g.devMode) {
        console.log("Sending this:");
        console.log(obj);
    }
    g.ws.send(JSON.stringify(obj));
}

function wsOnOpen() {
    if (g.devMode) {
        console.log("Connected to net-layer");
    }

    wsSendObj({
        type: "hello",
        location: getLocation(),
        theme: g.preferences.theme,
    });
}

function getImages(props) {
    if (props.type == "image") {
        return [props];
    } else if (props.type == "container") {
        let result = [];
        for (const child of props.children) {
            result = result.concat(getImages(child));
        }
        return result;
    }
    return [];
}

async function preloadImages(root) {
    const images = getImages(root);
    const tasks = images.map(image => {
        image.img = new Image();
        image.img.src = image.src;
        return image.img.decode()
            .then(() => image.img)
            .catch(err => {
                console.warn(`Failed to preload image: ${image.src}`, err);
                return null; // mark as failed
            });
    });
    const results = await Promise.all(tasks);
    return results.filter(img => img !== null);
}

function getFragments(props) {
    if (props.is_fragment_container) {
        return [props];
    } else if (props.type == "container") {
        let result = [];
        for (const child of props.children) {
            result = result.concat(getFragments(child));
        }
        return result;
    }
    return [];
}

function setTheme(theme) {
    applyTheme(theme);

    // Only an actual change is cached. Otherwise, page default themes would
    // stick and reruns of other tabs would overwrite the user's choice.
    if (theme != g.preferences.theme) {
        g.preferences.theme = theme;
        cachePreferences();
    }
}

async function displayRerunResponse(msg) {
    // Preload images
    //-------------------
    await preloadImages(msg.root);

    const fragmentId = msg.root["fragment_id"];

    const oldFragContainer = document.querySelector(`.mg_fragment_container[data-mg-fragment-id="${fragmentId}"]`);
    if (!oldFragContainer) {
        // An ancestor fragment was rerun meanwhile and no longer renders this one
        return;
    }
    const oldFirstChild = oldFragContainer.firstElementChild;
    const oldFragOpacity = oldFirstChild ? parseFloat(getComputedStyle(oldFirstChild).opacity) : 1.0;
    // Building the new fragment moves reused elements out of the page (see
    // createAppElement), so the page can shrink for a moment. If anything
    // reads layout meanwhile, the browser clamps scroll positions, both of the
    // containers around the fragment and of those inside it. Save them now:
    // the ones around it are restored after the swap, the ones inside it by
    // createAppElement, on the new elements with the same ids.
    const ancestorScrollPositions = getAncestorScrollPositions(oldFragContainer);
    g.scrollSnapshot = getDescendantScrollPositions(oldFragContainer);

    oldFragContainer.style.visibility = "hidden";

    const newFragWrapper = document.createDocumentFragment();
    let newFragContainer;
    try {
        newFragContainer = createAppElement(newFragWrapper, msg.root, "");
    } finally {
        g.scrollSnapshot = null;
    }

    const headings = newFragContainer.querySelectorAll("h1, h2, h3, h4, h5, h6");
    for (let heading of headings) {
        if (!heading.hasAttribute("id")) continue;

        const url = location.href.split("#")[0] + "#" + heading.id;

        const icon = document.createElement("a");
        icon.innerHTML = `&#x${g.materialIcons["link"]};`;
        icon.classList.add("mg-header-link");
        icon.setAttribute("title", "Copy Link");
        icon.setAttribute("href", url);

        icon.onclick = () => navigator.clipboard.writeText(url);

        heading.appendChild(icon);
    }

    oldFragContainer.parentElement.insertBefore(newFragWrapper, oldFragContainer);
    oldFragContainer.remove();
    restoreScrollPositions(ancestorScrollPositions);

    for (const child of newFragContainer.children) {
        child.style.setProperty("--opacity", oldFragOpacity);
        child.style.setProperty("--transition-duration", "0.15s");
    }

    // Remove checkbox groups that ceased to exist
    //
    // TODO: I think this should actually be something done on the
    // disconnected event of the DD_Checkbox/DD_Radio component, when
    // the last checkbox of a group is removed.
    //-----------------------------------------------
    while (DD_Components.removeItemFromArrayIfCondition(DD_Checkbox.groups, (entry) => (entry.checkboxes.length == 0)));

    // Close dialog if not open
    //-----------------------------
    const dialog = document.querySelector(".mg-dialog");
    if (dialog) {
        const fragments = getFragments(msg.root);
        let openDialog = false;
        for (const fragment of fragments) {
            let el = dialog.querySelector(`[data-mg-fragment-id="${fragment.fragment_id}"]`);
            if (el != null) {
                openDialog = true;
                break;
            }
        }

        if (!openDialog) {
            DD_Popup.closeAll();
        }
    }

    // Initialize opacity transition
    setTimeout(() => {
        for (const child of newFragContainer.children) {
            child.style.setProperty("--opacity", 1.0);
        }
    }, 10);

    setTheme(msg.theme);
}

function getAncestorScrollPositions(elem) {
    const positions = [];
    for (let el = elem.parentElement; el; el = el.parentElement) {
        if (el.scrollTop || el.scrollLeft) {
            positions.push([el, el.scrollTop, el.scrollLeft]);
        }
    }
    return positions;
}

// Scrolled elements inside a fragment, by id, for createAppElement to restore
// on the elements that replace them
function getDescendantScrollPositions(elem) {
    const positions = new Map();
    for (const el of elem.querySelectorAll("[data-mg-id]")) {
        if (el.scrollTop || el.scrollLeft) {
            positions.set(el.getAttribute("data-mg-id"),
                          {top: el.scrollTop, left: el.scrollLeft, height: el.scrollHeight});
        }
    }
    return positions;
}

function restoreScrollPositions(positions) {
    for (const [el, top, left] of positions) {
        if (el.scrollTop != top) el.scrollTop = top;
        if (el.scrollLeft != left) el.scrollLeft = left;
    }
}

function queueRerunResponseDisplay(msg) {
    // displayRerunResponse waits for images to load, so without the queue a
    // later response could be displayed before an earlier one
    g.displayQueue = g.displayQueue
        .then(() => displayRerunResponse(msg))
        .catch((error) => console.error(error));
}

async function wsOnMessage(event) {
    //console.log("Receiving this (raw):");
    //console.log(event.data);

    const msg = JSON.parse(event.data);
    g.devMode = "dev_mode" in msg ? msg["dev_mode"] : false;

    if (g.devMode) {
        console.log("Receiving this (parsed):");
        console.log(msg);
    }

    if (msg.type == "response_rerun") {
        const fragmentId = g.requestFragments[msg.request_id] ?? "";
        delete g.requestFragments[msg.request_id];

        if (msg.error == null) {
            // We only display the returned state if it is the response we are
            // *finally* waiting for for this fragment. Otherwise, store it as
            // the fragment's last valid response and wait for the next one.
            // Responses for different fragments don't supersede each other.
            if (msg.request_id == g.latestRequestByFragment[fragmentId]) {
                delete g.lastValidResponseByFragment[fragmentId];
                queueRerunResponseDisplay(msg);
            } else {
                g.lastValidResponseByFragment[fragmentId] = msg;
            }
        } else if (msg.error.type == "InvalidState") {
            const lastValid = g.lastValidResponseByFragment[fragmentId];
            if (lastValid) {
                delete g.lastValidResponseByFragment[fragmentId];
                queueRerunResponseDisplay(lastValid);
            }
            ackInvalidState();
        }

        g.waitingRerun -= 1;
        g.reruns += 1;

        let rerun = g.reruns;

        requestAnimationFrame(()=>{
            if (rerun == 1) {
                magic.eventListener({type: "first_run_complete"});

                if (location.hash) {
                    requestAnimationFrame(()=>{
                        const elem = document.querySelector(location.hash);
                        if (elem) {
                            elem.scrollIntoView();
                        }
                    });
                }
            }

            magic.eventListener({type: "rerun_complete", rerun});
        })
    } else if (msg.type == "rerun_fragments") {
        for (let fragmentId of msg.fragments) {
            let events = [{
                type: "rerun_fragment",
                fragment_id: fragmentId
            }];
            requestUpdate(events);
        }
    } else if (msg.type == "please_refresh") {
        location.reload();
    } else if (msg.type == "response_hello") {
        g.sessionId = msg.session_id;
        g.devMode = msg.dev_mode;
        g.uploadMaxSize = msg.upload_max_size;
        g.uploadMaxFiles = msg.upload_max_files;
        if (g.devMode) {
            console.log(`Session: ${g.sessionId}`);
        }
        requestUpdate([]);
    }
}

function wsOnClose(event) {
    if (g.devMode) {
        console.log("Disconnected from net-layer");
    }
}

function wsOnError(err) {
    console.error(err);
}

function MG_SetSidebarState(sidebarElem, state) {
    const btn = sidebarElem.querySelector(".mg-sidebar-toggle-button");

    if (state == "open") {
        sidebarElem.classList.add("mg-show");
        if (btn) {
            btn.innerHTML = sidebarElem.dataset.mgCloseLabel;
        }
    } else {
        sidebarElem.classList.remove("mg-show");
        if (btn) {
            btn.innerHTML = sidebarElem.dataset.mgOpenLabel;
        }
    }
}

function MG_ToggleSidebar(event) {
    const btn = event.currentTarget;
    const sidebarElem = btn.parentElement.parentElement;

    if (sidebarElem.classList.contains("mg-show")) {
        MG_SetSidebarState(sidebarElem, "closed");
    } else {
        MG_SetSidebarState(sidebarElem, "open");
    }
}

async function loadIconMap(url) {
    const text = await fetch(url).then(r => r.text());

    const map = {};
    for (const line of text.split(/\r?\n/)) {
        if (!line.trim()) continue;
        const [name, code] = line.trim().split(/\s+/);
        map[name] = code;
    }
    return map;
}

//------------------------
// Error handling
//------------------------
function isMobileBrowser() {
  let check = false;
  (function(a){if(/(android|bb\d+|meego).+mobile|avantgo|bada\/|blackberry|blazer|compal|elaine|fennec|hiptop|iemobile|ip(hone|od)|iris|kindle|lge |maemo|midp|mmp|mobile.+firefox|netfront|opera m(ob|in)i|palm( os)?|phone|p(ixi|re)\/|plucker|pocket|psp|series(4|6)0|symbian|treo|up\.(browser|link)|vodafone|wap|windows ce|xda|xiino/i.test(a)||/1207|6310|6590|3gso|4thp|50[1-6]i|770s|802s|a wa|abac|ac(er|oo|s\-)|ai(ko|rn)|al(av|ca|co)|amoi|an(ex|ny|yw)|aptu|ar(ch|go)|as(te|us)|attw|au(di|\-m|r |s )|avan|be(ck|ll|nq)|bi(lb|rd)|bl(ac|az)|br(e|v)w|bumb|bw\-(n|u)|c55\/|capi|ccwa|cdm\-|cell|chtm|cldc|cmd\-|co(mp|nd)|craw|da(it|ll|ng)|dbte|dc\-s|devi|dica|dmob|do(c|p)o|ds(12|\-d)|el(49|ai)|em(l2|ul)|er(ic|k0)|esl8|ez([4-7]0|os|wa|ze)|fetc|fly(\-|_)|g1 u|g560|gene|gf\-5|g\-mo|go(\.w|od)|gr(ad|un)|haie|hcit|hd\-(m|p|t)|hei\-|hi(pt|ta)|hp( i|ip)|hs\-c|ht(c(\-| |_|a|g|p|s|t)|tp)|hu(aw|tc)|i\-(20|go|ma)|i230|iac( |\-|\/)|ibro|idea|ig01|ikom|im1k|inno|ipaq|iris|ja(t|v)a|jbro|jemu|jigs|kddi|keji|kgt( |\/)|klon|kpt |kwc\-|kyo(c|k)|le(no|xi)|lg( g|\/(k|l|u)|50|54|\-[a-w])|libw|lynx|m1\-w|m3ga|m50\/|ma(te|ui|xo)|mc(01|21|ca)|m\-cr|me(rc|ri)|mi(o8|oa|ts)|mmef|mo(01|02|bi|de|do|t(\-| |o|v)|zz)|mt(50|p1|v )|mwbp|mywa|n10[0-2]|n20[2-3]|n30(0|2)|n50(0|2|5)|n7(0(0|1)|10)|ne((c|m)\-|on|tf|wf|wg|wt)|nok(6|i)|nzph|o2im|op(ti|wv)|oran|owg1|p800|pan(a|d|t)|pdxg|pg(13|\-([1-8]|c))|phil|pire|pl(ay|uc)|pn\-2|po(ck|rt|se)|prox|psio|pt\-g|qa\-a|qc(07|12|21|32|60|\-[2-7]|i\-)|qtek|r380|r600|raks|rim9|ro(ve|zo)|s55\/|sa(ge|ma|mm|ms|ny|va)|sc(01|h\-|oo|p\-)|sdk\/|se(c(\-|0|1)|47|mc|nd|ri)|sgh\-|shar|sie(\-|m)|sk\-0|sl(45|id)|sm(al|ar|b3|it|t5)|so(ft|ny)|sp(01|h\-|v\-|v )|sy(01|mb)|t2(18|50)|t6(00|10|18)|ta(gt|lk)|tcl\-|tdg\-|tel(i|m)|tim\-|t\-mo|to(pl|sh)|ts(70|m\-|m3|m5)|tx\-9|up(\.b|g1|si)|utst|v400|v750|veri|vi(rg|te)|vk(40|5[0-3]|\-v)|vm40|voda|vulc|vx(52|53|60|61|70|80|81|83|85|98)|w3c(\-| )|webc|whit|wi(g |nc|nw)|wmlb|wonu|x700|yas\-|your|zeto|zte\-/i.test(a.substr(0,4))) check = true;})(navigator.userAgent||navigator.vendor||window.opera);
  return check;
}

// Taken from https://gist.github.com/hkulekci/3433850
function getOSName() {
    // This script sets OSName variable as follows:
    // "Windows"    for all versions of Windows
    // "MacOS"      for all versions of Macintosh OS
    // "Linux"      for all versions of Linux
    // "UNIX"       for all other UNIX flavors
    // "Unknown OS" indicates failure to detect the OS

    var OSName="Unknown OS";
    if (navigator.appVersion.indexOf("Win")!=-1) OSName="Windows";
    if (navigator.appVersion.indexOf("Mac")!=-1) OSName="MacOS";
    if (navigator.appVersion.indexOf("X11")!=-1) OSName="UNIX";
    if (navigator.appVersion.indexOf("Linux")!=-1) OSName="Linux";

    return OSName;
}

function getBrowser() {
    let nVer = navigator.appVersion;
    let nAgt = navigator.userAgent;
    let browserName  = navigator.appName;
    let fullVersion  = ''+parseFloat(navigator.appVersion);
    let majorVersion = parseInt(navigator.appVersion,10);
    let nameOffset,verOffset,ix;

    // In Opera, the true version is after "Opera" or after "Version"
    if ((verOffset=nAgt.indexOf("Opera"))!=-1) {
     browserName = "Opera";
     fullVersion = nAgt.substring(verOffset+6);
     if ((verOffset=nAgt.indexOf("Version"))!=-1)
       fullVersion = nAgt.substring(verOffset+8);
    }
    // In MSIE, the true version is after "MSIE" in userAgent
    else if ((verOffset=nAgt.indexOf("MSIE"))!=-1) {
     browserName = "Microsoft Internet Explorer";
     fullVersion = nAgt.substring(verOffset+5);
    }
    // In Chrome, the true version is after "Chrome"
    else if ((verOffset=nAgt.indexOf("Chrome"))!=-1) {
     browserName = "Chrome";
     fullVersion = nAgt.substring(verOffset+7);
    }
    // In Safari, the true version is after "Safari" or after "Version"
    else if ((verOffset=nAgt.indexOf("Safari"))!=-1) {
     browserName = "Safari";
     fullVersion = nAgt.substring(verOffset+7);
     if ((verOffset=nAgt.indexOf("Version"))!=-1)
       fullVersion = nAgt.substring(verOffset+8);
    }
    // In Firefox, the true version is after "Firefox"
    else if ((verOffset=nAgt.indexOf("Firefox"))!=-1) {
     browserName = "Firefox";
     fullVersion = nAgt.substring(verOffset+8);
    }
    // In most other browsers, "name/version" is at the end of userAgent
    else if ( (nameOffset=nAgt.lastIndexOf(' ')+1) <
              (verOffset=nAgt.lastIndexOf('/')) )
    {
     browserName = nAgt.substring(nameOffset,verOffset);
     fullVersion = nAgt.substring(verOffset+1);
     if (browserName.toLowerCase()==browserName.toUpperCase()) {
      browserName = navigator.appName;
     }
    }

    // trim the fullVersion string at semicolon/space if present
    if ((ix=fullVersion.indexOf(";"))!=-1)
       fullVersion=fullVersion.substring(0,ix);
    if ((ix=fullVersion.indexOf(" "))!=-1)
       fullVersion=fullVersion.substring(0,ix);

    majorVersion = parseInt(''+fullVersion,10);
    if (isNaN(majorVersion)) {
     fullVersion  = ''+parseFloat(navigator.appVersion);
     majorVersion = parseInt(navigator.appVersion,10);
    }

    let result = browserName + " " + fullVersion;

    return result;
}

function canSend(msgType) {
    let coolDown = g.coolDown[msgType];
    if (coolDown) {
        if (coolDown.cooling) {
            if (coolDown.counter + 1 <= coolDown.maxSends) {
                return true;
            } else {
                return false;
            }
        } else {
            return true;
        }
    } else {
        return true;
    }
}

function msgSent(msgType) {
    let coolDown = g.coolDown[msgType];
    if (coolDown) {
        if (coolDown.cooling) {
            ++coolDown.counter;
        } else {
            setTimeout(function() {
                coolDown.cooling = false;
                coolDown.counter = 0;
            }, coolDown.interval*1000);
            coolDown.cooling = true;
            coolDown.counter = 1;
        }
    }
}

function sendClientSideError(error) {
    if (!canSend("ClientSideError")) return;

    g.ws.send(JSON.stringify(error));

    msgSent("ClientSideError");
}

function errorHandler(event) {
    let filePath = event.filename.split("/");
    let fileName = filePath[filePath.length-1];

    let location = fileName + "(" + event.lineno + ")";
    let message = event.message;
    let stack = [];
    if (event.error) {
        stack = event.error.stack.split("\n");
    }

    let ignoredMessages = ["ResizeObserver loop limit exceeded"];

    if (!ignoredMessages.includes(message)) {
        let payload = {
            type: "error",
            location,
            message,
            stack,
            browser: getBrowser(),
            os: getOSName()
        };

        sendClientSideError(payload);
    }
}

function cachePreferences() {
    try {
        localStorage.setItem('mg_preferences', JSON.stringify(g.preferences));
    } catch (err) {
        console.warn("Failed to cache preferences", err);
    }
}

(async function main(){
    g.materialIcons = await loadIconMap("/Magic.jl/fonts/MaterialIconsOutlined-Regular.codepoints");

    let wsEndpoint = `wss://${location.host}`;
    if (location.protocol == "http:") {
        wsEndpoint = `ws://${location.host}`;
    }

    g.ws = new WebSocket(wsEndpoint, ["ws"]);
    g.ws.addEventListener("open", wsOnOpen);
    g.ws.addEventListener("message", wsOnMessage);
    g.ws.addEventListener("close", wsOnClose);
    g.ws.addEventListener("error", wsOnError);

    window.customElements.define("mg-icon", MG_Icon);

    // Error handling
    //----------------
    g.coolDown["ClientSideError"] = {
        cooling: false,
        counter: 0,
        interval: 1, // interval between cooldown timer reset
        maxSends: 10 // max messages within interval
    };

    window.addEventListener("error", errorHandler);
})();
