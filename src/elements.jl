# Button
#-----------
function create_button(
    widgets::Dict{String, Widget},
    parent::Dict,
    label::String,
    style::String,
    icon::String,
    onclick::Function,
    args::Union{Vector, Tuple},
    download_path::Union{String, Nothing},
    download_name::Union{String, Nothing},
    css::Dict,
)::Bool

    # Input validation
    #---------------------
    assert_string_in_list(@named(style), ("primary", "secondary", "naked", "close_dialog"))

    if !isempty(icon)
        assert_valid_material_icon(@named(icon))
    end

    if !function_accepts_arg_count(onclick, length(args))
        throw(InvalidArgument(@named(onclick), "`onclick` should accept the same number of arguments passed in `args` ($(length(args)))."))
    end

    if !isnothing(download_path)
        if isfile(download_path)
            served_files_path = get_serveable_dir() * "/"
            # NOTE: Normalized because the net layer also checks that the path
            # starts with the serveable dir before serving the file.
            full_path = normalize_path(realpath(download_path))
            if !is_serveable_path(full_path)
                throw(InvalidArgument(@named(download_path), "The file to be downloaded must live inside .Magic at \"$(served_files_path)\".\nThese functions might help you: gen_serveable_path(...), make_serveable_copy(...), move_to_serveable_dir(...).\nCheck out the download_button() documentation to learn more."))
            end
            download_path = full_path
        else
            throw(InvalidArgument(@named(download_path), "The file does not exist or is not a file."))
        end
    end

    if !isnothing(download_name)
        if !is_valid_filename(download_name)
            throw(InvalidArgument(@named(download_name), "That is not a valid file name."))
        end
    end

    props = Dict{String, Any}(
        "type" => "button",
        "label" => label,
        "style" => style,
        "icon" => icon,
        "css" => css,
    )

    props["local_id"] = bytes2hex(sha256(JSON.json(props)))
    props["container_id"] = parent["id"]
    props["id"] = "$(props["container_id"])/$(props["local_id"])"

    props["download_path"] = download_path
    props["download_name"] = download_name

    push!(parent["children"], props)

    widget = nothing

    if haskey(widgets, props["id"])
        widget = widgets[props["id"]]
        widget.alive = true
    else
        widget = Widget()
        widget.kind = WidgetKind_Button
        widget.id = props["id"]
        widget.fragment_id = top_fragment().id
        widget.value = false
        widget.onclick = onclick
        widget.args = collect(args)
        widgets[props["id"]] = widget
    end

    widget.props = props

    return widget.value
end

"""
# button

Display a button widget.

### Function Signature

```julia
function button(
    label           ::String                    ="";
    style           ::String                    ="secondary",
    icon            ::String                    ="",
    fill_width      ::Bool                      =false,
    font_weight     ::Union{String, Nothing}    =nothing,
    padding         ::Union{String, Nothing}    =nothing,
    justify_content ::Union{String, Nothing}    =nothing,
    background      ::Union{String, Nothing}    =nothing,
    hover_background::Union{String, Nothing}    =nothing,
    onclick         ::Function                  =()->(),
    args            ::Union{Vector, Tuple}      =Vector(),
    css             ::Dict                      =Dict()
)::Bool
```

 Argument  | Description
:---------- |:-------------
 `label`   | A `String` to be displayed inside the button. It can contain HTML.
 `style`   | A `String` specifying the predefined style to be applied to the button. Possible values: `primary`, `secondary` (default), or `naked`.
 `icon`    | A `String` in the format `material/icon_name`. Example: `material/thumb_up`.<br/><br/>Check out [Material Icons](https://fonts.google.com/icons?icon.set=Material+Icons) to learn the icon names.
 `fill_width` | A `Bool` indicating whether the button should expand to fill the available horizontal space. Default: `false`.
 `font_weight` | An optional `String` specifying the font weight of the button label. Corresponds to the CSS `font-weight` property. Example values: `"normal"`, `"bold"`, `"600"`.
 `padding` | An optional `String` specifying the inner spacing of the button. Corresponds to the CSS `padding` property. Example: `"0.5rem 1rem"`.
 `justify_content` | An optional `String` controlling the horizontal alignment of the button content. Corresponds to the CSS `justify-content` property. Example values: `flex-start`, `center`, `space-between`.
 `background` | An optional `String` specifying the background color of the button using a CSS color value. Overrides the color defined by `style`.
 `hover_background` | An optional `String` specifying the background color of the button when the mouse hovers over it, using a CSS color value.
 `onclick` | A callback `Function`. This function will be called when the button is clicked, before the app script is rerun.
 `args`    | A `Vector` or `Tuple` of arguments that will be passed to the `onclick` callback function.
 `css`     | A `Dict` of additional CSS properties applied to the button element.

### Return Value

`true` if the button was clicked, `false` otherwise.
"""
function button(
    label           ::String                    ="";
    style           ::String                    ="secondary",
    icon            ::String                    ="",
    fill_width      ::Bool                      =false,
    font_weight     ::Union{String, Nothing}    =nothing,
    padding         ::Union{String, Nothing}    =nothing,
    justify_content ::Union{String, Nothing}    =nothing,
    background      ::Union{String, Nothing}    =nothing,
    hover_background::Union{String, Nothing}    =nothing,
    highlight       ::Bool                      =false,
    onclick         ::Function                  =()->(),
    args            ::Union{Vector, Tuple}      =Vector(),
    css             ::Dict                      =Dict()
)::Bool

    task = ensure_app_task_exists()
    widgets = task.session.widgets
    parent = top_container()

    set_css_to_achieve_layout(css, parent, fill_width, false)

    if !isnothing(padding)
        set_css_if_not_set(css, "padding", padding)
    end

    if !isnothing(justify_content)
        set_css_if_not_set(css, "justify-content", justify_content)
    end

    if highlight
        set_css_if_not_set(css, "--button-bg", "var(--mg-button-highlight-background)")
    elseif !isnothing(background)
        set_css_if_not_set(css, "--button-bg", background)
    end

    if !isnothing(hover_background)
        set_css_if_not_set(css, "--button-hover-bg", hover_background)
    end

    if !isnothing(font_weight)
        set_css_if_not_set(css, "font-weight", font_weight)
    end

    return create_button(widgets, parent, label, style, icon, onclick, args, nothing, nothing, css)
end

# Download Button
#-----------------
"""
# download_button

Creates a download button widget. It behaves similarly to
[`button()`](/docs/version/latest/api-reference/interface-elements/button),
but with the additional effect of starting a download.

### Function Signature

```julia
function download_button(
    label       ::String,
    file_path   ::String;
    file_name   ::Union{String, Nothing}    =nothing,
    style       ::String                    ="secondary",
    icon        ::String                    ="material/download",
    onclick     ::Function                  =()->(),
    args        ::Union{Vector, Tuple}      =Vector()
)::Bool
```

 Argument     | Description
:------------------ |:-----------
 `label`   | A `String` to be displayed inside the button. It can contain HTML.
 `file_path`    | A `String` specifying the file to be downloaded. The file must live inside `.Magic/served-files/` somewhere. See [`.Magic` directory](/docs/version/latest/getting-started/basic-concepts#the-magic-directory) to learn more.
 `file_name`    | A `String` specifying the name with which the file should be saved in the client side.
 `style`   | A `String`. Should be either `primary`, `secondary`, or `naked`. Default: `secondary`.
 `icon`    | A `String` in the format `material/icon_name`. Example: `material/thumb_up`.<br/><br/>Check out [Material Icons](https://fonts.google.com/icons?icon.set=Material+Icons) to learn the icon names.
 `onclick` | A callback `Function`. This function will be called when the button is clicked, before the app script is rerun.
 `args`    | A `Vector` or `Tuple` of arguments that will be passed to the `onclick` callback function.

### Return Value

`true` if the button was clicked, `false` otherwise.

### Generating downloadable files

The provided `file_path` may or may not point to an existing file.
It can point to a path inside `.Magic/served-files` where the file will be
generated when the download button is clicked. Example:

```julia
serveable_path = gen_serveable_path(".png")
if download_button("Download", serveable_path)
    # Generate file here and save it at `serveable_path`
end
```

Alternatively, you can generate the file within the `onclick` callback. Example:

```julia
function gen_file(path)
    # Generate file here and save it at `path`
end

serveable_path = gen_serveable_path(".png")
download_button("Download", serveable_path, onclick=gen_file, args=[serveable_path])
```

### Example

See [Image Filters Demo](https://magic.coisasdodavi.net/examples/image-filters) for a
`download_button` usage example.
"""
function download_button(
    label       ::String,
    file_path   ::String;
    file_name   ::Union{String, Nothing}    =nothing,
    style       ::String                    ="secondary",
    icon        ::String                    ="material/download",
    onclick     ::Function                  =()->(),
    args        ::Union{Vector, Tuple}      =Vector()
)::Bool

    task = ensure_app_task_exists()
    widgets = task.session.widgets
    if file_name === nothing
        file_name = basename(file_path)
    end
    return create_button(widgets, top_container(), label, style, icon, onclick, args, file_path, file_name, Dict())
end

# Text Input
#-----------
function create_text_input(
    widgets::Dict{String, Widget},
    parent::Dict,
    user_id::Any,
    label::String,
    initial_value::Union{String, Nothing},
    placeholder::Union{String, Nothing},
    onchange::Function,
    args::Union{Vector, Tuple},
    css::Dict
)::Union{String, Nothing}

    # Input validation
    #-------------------

    # onchange validation
    if !function_accepts_arg_count(onchange, length(args))
        throw(InvalidArgument(@named(onchange), "`onchange` should accept the same number of arguments passed in `args` ($(length(args)))."))
    end

    default_value = maybe_get_default_value(user_id)
    if !isnothing(default_value) && !ismissing(default_value)
        if !(default_value isa AbstractString)
            throw(InvalidArgument(@named(default_value), "You tried to assign to a text_input a default value that is not an AbstractString."))
        end
    end

    props = Dict(
        "type" => "text_input",
        "user_id" => user_id,
        "label" => label,
        "default_value" => default_value,
        "initial_value" => initial_value,
        "placeholder" => placeholder,
        "css" => css,
    )

    if props["placeholder"] == nothing
        props["placeholder"] = coalesce(default_value, "")
    end

    props["local_id"] = bytes2hex(sha256(JSON.json(props)))
    props["container_id"] = parent["id"]
    props["id"] = "$(props["container_id"])/$(props["local_id"])"

    push!(parent["children"], props)

    widget = nothing

    if haskey(widgets, props["id"])
        widget = widgets[props["id"]]
        widget.alive = true
    else
        widget = Widget()
        widget.kind = WidgetKind_TextInput
        widget.id = props["id"]
        widget.fragment_id = top_fragment().id
        widget.user_id = props["user_id"]
        widget.value = props["initial_value"]
        widget.onchange = onchange
        widget.args = collect(args)
        widgets[props["id"]] = widget
    end

    props["value"] = widget.value
    widget.props = props

    return coalesce(widget.value, default_value)
end

"""
# text_input

Display a text input widget.

### Function Signature

```julia
function text_input(
    label           ::String;
    id              ::Any                       =nothing,
    show_label      ::Bool                      =true,
    fill_width      ::Bool                      =false,
    initial_value   ::Union{String, Nothing}    =nothing,
    placeholder     ::Union{String, Nothing}    =nothing,
    onchange        ::Function                  =()->(),
    args            ::Union{Vector, Tuple}      =Vector(),
    css             ::Dict                      =Dict()
)::Union{String, Nothing}
```

 Argument           | Description
:------------------ |:-----------
 `label`            | A `String` to be displayed as the label for the text input. It can contain HTML.
 `id`              | An optional identifier for the widget. If provided, it is used to uniquely identify the widget so you can reference it in other functions, like [`get_value()`](/docs/version/latest/api-reference/interface-elements/get_value) and [`set_value()`](/docs/version/latest/api-reference/interface-elements/get_value#setvalue).
 `show_label`       | A `Bool` indicating whether the label should be displayed. Default: `true`.
 `fill_width`       | A `Bool` indicating whether the text input should expand to fill the available horizontal space. Default: `false`.
 `initial_value`    | Either a `String` specifying the initial text value of the input, or `nothing` (default). If `nothing` is provided, the initial value will be the default value previously set with [`set_default_value()`](/docs/version/latest/api-reference/interface-elements/get_value#setdefaultvalue) if any; otherwise, the widget will be initialized with value `nothing`.
 `placeholder`      | A `String` shown as placeholder text when the widget's value is `nothing`.
 `onchange`         | A callback `Function`. This function is called when the text input value changes, before the app script is rerun.
 `args`             | A `Vector` or `Tuple` of arguments that will be passed to the `onchange` callback function.
 `css`               | A `Dict` of additional CSS properties applied to the text input element.

### Return Value

The `String` value of the text input, if any. Otherwise, `nothing` is returned.

### Example

See [To-do list](https://magic.coisasdodavi.net/examples/todo).
"""
function text_input(
    label           ::String;
    id              ::Any                       =nothing,
    show_label      ::Bool                      =true,
    fill_width      ::Bool                      =false,
    initial_value   ::Union{String, Nothing}    =nothing,
    placeholder     ::Union{String, Nothing}    =nothing,
    onchange        ::Function                  =()->(),
    args            ::Union{Vector, Tuple}      =Vector(),
    css             ::Dict                      =Dict()
)::Union{String, Nothing}

    task = ensure_app_task_exists()
    parent = top_container()
    widgets = task.session.widgets

    container_css = Dict()
    set_css_to_achieve_layout(container_css, parent, fill_width, false)

    if !isempty(label) && show_label
        col = column(gap="0.3em", css=container_css)
        col.html("label", label, css=Dict("font-size" => "0.9rem"))
        parent = col.container
    end

    set_css_to_achieve_layout(css, parent, fill_width, false)

    return create_text_input(widgets, parent, id, label, initial_value, placeholder, onchange, args, css)
end

# Number Input
#---------------
function create_number_input(
    widgets::Dict{String, Widget},
    parent::Dict,
    user_id::Any,
    label::String,
    initial_value::Union{Real, Nothing},
    placeholder::Union{String, Nothing},
    num_type::Union{Type{<:Real}, Nothing},
    precision::Int,
    min::Union{Real, Nothing},
    max::Union{Real, Nothing},
    step::Real,
    decimal_separator::String,
    thousands_separator::String,
    onchange::Function,
    args::Union{Vector, Tuple},
    css::Dict
)::Union{Real, Nothing}

    # Input validation
    #--------------------

    # onchange validation
    if !function_accepts_arg_count(onchange, length(args))
        throw(InvalidArgument(@named(onchange), "`onchange` should accept the same number of arguments passed in `args` ($(length(args)))."))
    end

    default_value = maybe_get_default_value(user_id)
    if !ismithing(default_value)
        if !(default_value isa Real)
            throw(InvalidArgument(@named(default_value), "You tried to assign to a number_input a default value that is not a Real."))
        end
    end

    # Infer num_type and enforce it
    #----------------------------------
    if isnothing(num_type)
        if     initial_value isa AbstractFloat num_type = typeof(initial_value)
        elseif default_value isa AbstractFloat num_type = typeof(default_value)
        elseif min isa AbstractFloat           num_type = typeof(min)
        elseif max isa AbstractFloat           num_type = typeof(max)
        elseif !ismithing(initial_value)       num_type = typeof(initial_value)
        elseif !ismithing(default_value)       num_type = typeof(default_value)
        else                                   num_type = Float64 end
    end

    if !ismithing(initial_value) initial_value = convert(num_type, initial_value) end
    if !ismithing(default_value) default_value = convert(num_type, default_value) end
    if !ismithing(min)           min           = convert(num_type, min) end
    if !ismithing(max)           max           = convert(num_type, max) end
    step                                       = convert(num_type, step)

    # Range validation
    if !ismithing(min) && !ismithing(max)
        if min >= max
            min_max = (min, max)
            throw(InvalidArgument(@named(min_max), "Invalid number_input interval. `min` should be lesser than `max`."))
        end
    end

    if !ismithing(min)
        if !ismithing(initial_value) initial_value = Base.max(min, initial_value) end
        if !ismithing(default_value) default_value = Base.max(min, default_value) end
    end

    if !ismithing(max)
        if !ismithing(initial_value) initial_value = Base.min(max, initial_value) end
        if !ismithing(default_value) default_value = Base.min(max, default_value) end
    end

    # Ensure step for integer type
    if num_type <: Integer
        if ismithing(step) step = one(num_type) end
    end

    props = Dict(
        "type" => "number_input",
        "user_id" => user_id,
        "label" => label,
        "default_value" => default_value,
        "initial_value" => initial_value,
        "placeholder" => placeholder,
        "num_type" => num_type,
        "precision" => num_type <: Integer ? 0 : precision,
        "min" => min,
        "max" => max,
        "step" => step,
        "decimal_separator" => decimal_separator,
        "thousands_separator" => thousands_separator,
        "css" => css,
    )

    if isnothing(props["placeholder"])
        props["placeholder"] = coalesce(default_value, "")
    end

    props["local_id"] = bytes2hex(sha256(JSON.json(props)))
    props["container_id"] = parent["id"]
    props["id"] = "$(props["container_id"])/$(props["local_id"])"

    push!(parent["children"], props)

    widget = nothing

    if haskey(widgets, props["id"])
        widget = widgets[props["id"]]
        widget.alive = true
    else
        widget = Widget()
        widget.kind = WidgetKind_NumberInput
        widget.id = props["id"]
        widget.fragment_id = top_fragment().id
        widget.user_id = props["user_id"]
        widget.value = !isnothing(initial_value) ? convert(num_type, initial_value) : nothing
        widget.onchange = onchange
        widget.args = collect(args)
        widgets[props["id"]] = widget
    end

    props["value"] = widget.value
    widget.props = props

    return coalesce(widget.value, default_value)
end

"""
# number_input

Display a number input widget.

### Function Signature

```julia
function number_input(
    label               ::String;
    initial_value       ::Union{Real, Nothing}          =nothing,
    placeholder         ::Union{String, Nothing}        =nothing,
    num_type            ::Union{Type{<:Real}, Nothing}  =nothing,
    precision           ::Integer                       =1,
    min                 ::Union{Real, Nothing}          =nothing,
    max                 ::Union{Real, Nothing}          =nothing,
    step                ::Real                          =1.0,
    decimal_separator   ::String                        =".",
    thousands_separator ::String                        ="",
    show_label          ::Bool                          =true,
    fill_width          ::Bool                          =false,
    id                  ::Any                           =nothing,
    onchange            ::Function                      =()->(),
    args                ::Union{Vector, Tuple}          =Vector(),
    css                 ::Dict                          =Dict()
)::Union{Real, Nothing}
```

 Argument           | Description
:------------------ |:-----------
 `label`            | A `String` to be displayed as the label for the text input. It can contain HTML.
 `initial_value`    | Either a `Real` specifying the initial value of the input, or `nothing` (default). If `nothing`, the initial value will be the default value previously set with [`set_default_value()`](/docs/version/latest/api-reference/interface-elements/get_value#setdefaultvalue) if any; otherwise, the widget will be initialized with value `nothing`.
 `placeholder`      | A `String` shown as placeholder when the widget's value is `nothing`. Default: `nothing`.
 `num_type`       | A subtype of `Real` indicating the concrete type to which the widget parameters should be converted. If `nothing`, the concrete type is infered from the parameters of the widget, prioritizing `AbstractFloat` subtypes over `Integer`.
 `precision`       | An `Integer` specifying how many decimal places should be displayed by the widget. If `num_type` is an `Integer`, this parameter is ignored.
 `min`       | A `Real` specifying the minimum value allowed in the widget, or `nothing` (default) indicating that there is no minimum value.
 `max`       | A `Real` specifying the maximum value allowed in the widget, or `nothing` (default) indicating that there is no maximum value.
 `step`       | A `Real` specifying the size of the increment/decrement applied when clicking the `-` and `+` buttons in the widget.
 `decimal_separator`       | A `String` specifying the character that should be used as decimal separator. Default: `"."`.
 `thousands_separator`       | A `String` specifying the character that should be used as thousands separator. Default: `""`.
 `show_label`       | A `Bool` indicating whether the label should be displayed. Default: `true`.
 `fill_width`       | A `Bool` indicating whether the text input should expand to fill the available horizontal space. Default: `false`.
 `id`              | An optional identifier for the widget. If provided, it is used to uniquely identify the widget so you can reference it in other functions, like [`get_value()`](/docs/version/latest/api-reference/interface-elements/get_value) and [`set_value()`](/docs/version/latest/api-reference/interface-elements/get_value#setvalue).
 `onchange`         | A callback `Function`. This function is called when the number input value changes, before the app script is rerun.
 `args`             | A `Vector` or `Tuple` of arguments that will be passed to the `onchange` callback function.
 `css`               | A `Dict` of additional CSS properties applied to the input element.

### Return Value

The current value of the number input converted to the provided or infered
`num_type`; or `nothing` if no value has been assigned to the widget.

### Example

See [Probability Viewer](https://magic.coisasdodavi.net/examples/probability-density).
"""
function number_input(
    label               ::String;
    initial_value       ::Union{Real, Nothing}          =nothing,
    placeholder         ::Union{String, Nothing}        =nothing,
    num_type            ::Union{Type{<:Real}, Nothing}  =nothing,
    precision           ::Integer                       =1,
    min                 ::Union{Real, Nothing}          =nothing,
    max                 ::Union{Real, Nothing}          =nothing,
    step                ::Real                          =1.0,
    decimal_separator   ::String                        =".",
    thousands_separator ::String                        ="",
    show_label          ::Bool                          =true,
    fill_width          ::Bool                          =false,
    id                  ::Any                           =nothing,
    onchange            ::Function                      =()->(),
    args                ::Union{Vector, Tuple}          =Vector(),
    css                 ::Dict                          =Dict()
)::Union{Real, Nothing}

    task = ensure_app_task_exists()
    parent = top_container()
    widgets = task.session.widgets

    container_css = Dict()
    set_css_to_achieve_layout(container_css, parent, fill_width, false)

    if !isempty(label) && show_label
        col = column(gap="0.3em", css=container_css)
        col.html("label", label, css=Dict("font-size" => "0.9rem"))
        parent = col.container
    end

    set_css_to_achieve_layout(css, parent, fill_width, false)

    return create_number_input(widgets, parent, id, label, initial_value, placeholder, num_type, precision, min, max, step, decimal_separator, thousands_separator, onchange, args, css)
end

# Slider
#----------
function create_slider(
    widgets::Dict{String, Widget},
    parent::Dict,
    user_id::Any,
    label::String,
    initial_value::Union{Real, Nothing},
    num_type::Union{Type{<:Real}, Nothing},
    precision::Int,
    min::Real,
    max::Real,
    step::Union{Real, Nothing},
    decimal_separator::String,
    thousands_separator::String,
    onchange::Function,
    args::Union{Vector, Tuple},
    css::Dict
)::Real

    # Input validation
    #--------------------

    # onchange validation
    if !function_accepts_arg_count(onchange, length(args))
        throw(InvalidArgument(@named(onchange), "`onchange` should accept the same number of arguments passed in `args` ($(length(args)))."))
    end

    default_value = maybe_get_default_value(user_id)
    if !ismithing(default_value)
        if !(default_value isa Real)
            throw(InvalidArgument(@named(default_value), "You tried to assign to a slider a default value that is not a Real."))
        end
    end

    # Infer num_type and enforce it
    #----------------------------------
    if isnothing(num_type)
        if     initial_value isa AbstractFloat num_type = typeof(initial_value)
        elseif default_value isa AbstractFloat num_type = typeof(default_value)
        elseif min isa AbstractFloat           num_type = typeof(min)
        elseif max isa AbstractFloat           num_type = typeof(max)
        elseif !ismithing(initial_value)       num_type = typeof(initial_value)
        elseif !ismithing(default_value)       num_type = typeof(default_value)
        else                                   num_type = Float64 end
    end

    if !ismithing(initial_value) initial_value = convert(num_type, initial_value) end
    if !ismithing(default_value) default_value = convert(num_type, default_value) end
    if !ismithing(step)          step          = convert(num_type, step) end
    min                                        = convert(num_type, min)
    max                                        = convert(num_type, max)

    # Range validation
    if min >= max
        min_max = (min, max)
        throw(InvalidArgument(@named(min_max), "Invalid slider interval. `min` should be lesser than `max`."))
    end

    # Value clamping
    if !ismithing(initial_value) initial_value = clamp(initial_value, min, max) end
    if !ismithing(default_value) default_value = clamp(default_value, min, max) end

    # Ensure step for integer type
    if num_type <: Integer
        if ismithing(step) step = one(num_type) end
    end

    props = Dict(
        "type" => "slider",
        "user_id" => user_id,
        "label" => label,
        "default_value" => default_value,
        "initial_value" => initial_value,
        "num_type" => num_type,
        "precision" => num_type <: Integer ? 0 : precision,
        "min" => min,
        "max" => max,
        "step" => step,
        "decimal_separator" => decimal_separator,
        "thousands_separator" => thousands_separator,
        "css" => css,
    )

    if isnothing(props["initial_value"])
        props["initial_value"] = coalesce(default_value, props["min"])
    end

    props["local_id"] = bytes2hex(sha256(JSON.json(props)))
    props["container_id"] = parent["id"]
    props["id"] = "$(props["container_id"])/$(props["local_id"])"

    push!(parent["children"], props)

    widget = nothing

    if haskey(widgets, props["id"])
        widget = widgets[props["id"]]
        widget.alive = true
    else
        widget = Widget()
        widget.kind = WidgetKind_Slider
        widget.id = props["id"]
        widget.fragment_id = top_fragment().id
        widget.user_id = props["user_id"]
        widget.value = props["initial_value"]
        widget.onchange = onchange
        widget.args = collect(args)
        widgets[props["id"]] = widget
    end

    props["value"] = widget.value
    widget.props = props

    return widget.value
end

"""
# slider

Display a slider widget.

### Function Signature

```julia
function slider(
    label               ::String;
    initial_value       ::Union{Real, Nothing}          =nothing,
    min                 ::Real                          =0.0,
    max                 ::Real                          =1.0,
    step                ::Union{Real, Nothing}          =nothing,
    precision           ::Integer                       =2,
    num_type            ::Union{Type{<:Real}, Nothing}  =nothing,
    decimal_separator   ::String                        =".",
    thousands_separator ::String                        ="",
    show_label          ::Bool                          =true,
    fill_width          ::Bool                          =false,
    id                  ::Any                           =nothing,
    onchange            ::Function                      =()->(),
    args                ::Union{Vector, Tuple}          =Vector(),
    css                 ::Dict                          =Dict()
)::Real
```

 Argument           | Description
:------------------ |:-----------
 `label`            | A `String` to be displayed as the label for the slider. It can contain HTML.
 `initial_value`    | Either a `Real` specifying the initial value of the slider, or `nothing` (default). If `nothing`, the initial value will be the default value previously set with [`set_default_value()`](/docs/version/latest/api-reference/interface-elements/get_value#setdefaultvalue) if any; otherwise, the widget will be initialized with the provided `min`.
 `min`              | A `Real` specifying the minimum value of the slider range. Default: `0.0`.
 `max`              | A `Real` specifying the maximum value of the slider range. Default: `1.0`.
 `step`       | A `Real` specifying the size of the increment/decrement when moving the slider, or `nothing` indicating that no fixed step is set, unless `num_type` turns out to be an `Integer`, in which case the step will be automatically set to `1`.
 `precision`        | An `Integer` specifying how many decimal places should be displayed for the slider value. Default: `2`.
 `num_type`       | A subtype of `Real` indicating the concrete type to which the widget parameters should be converted. If `nothing`, the concrete type is infered from the parameters of the widget, prioritizing `AbstractFloat` subtypes over `Integer`.
 `decimal_separator`   | A `String` specifying the character that should be used as decimal separator. Default: `"."`.
 `thousands_separator` | A `String` specifying the character that should be used as thousands separator. Default: `","`.
 `show_label`       | A `Bool` indicating whether the label should be displayed. Default: `true`.
 `fill_width`       | A `Bool` indicating whether the slider should expand to fill the available horizontal space. Default: `false`.
 `id`               | An optional identifier for the widget. If provided, it is used to uniquely identify the widget so you can reference it in other functions, like [`get_value()`](/docs/version/latest/api-reference/interface-elements/get_value) and [`set_value()`](/docs/version/latest/api-reference/interface-elements/get_value#setvalue).
 `onchange`         | A callback `Function`. This function is called when the slider value changes, before the app script is rerun.
 `args`             | A `Vector` or `Tuple` of arguments that will be passed to the `onchange` callback function.
 `css`              | A `Dict` of additional CSS properties applied to the slider element.

### Return Value

The current `Real` value of the slider.

### Example

See [Sliding Curves](https://magic.coisasdodavi.net/examples/curves).
"""
function slider(
    label               ::String;
    initial_value       ::Union{Real, Nothing}          =nothing,
    min                 ::Real                          =0.0,
    max                 ::Real                          =1.0,
    step                ::Union{Real, Nothing}          =nothing,
    precision           ::Integer                       =2,
    num_type            ::Union{Type{<:Real}, Nothing}  =nothing,
    decimal_separator   ::String                        =".",
    thousands_separator ::String                        ="",
    show_label          ::Bool                          =true,
    fill_width          ::Bool                          =false,
    id                  ::Any                           =nothing,
    onchange            ::Function                      =()->(),
    args                ::Union{Vector, Tuple}          =Vector(),
    css                 ::Dict                          =Dict()
)::Real

    task = ensure_app_task_exists()
    parent = top_container()
    widgets = task.session.widgets

    container_css = Dict()
    set_css_to_achieve_layout(container_css, parent, fill_width, false)

    if !fill_width
        container_css["width"] = "200px"
    end

    if !isempty(label) && show_label
        col = column(gap="0.3em", css=container_css)
        col.html("label", label, css=Dict("font-size" => "0.9rem"))
        parent = col.container
    end

    set_css_to_achieve_layout(css, parent, fill_width, false)

    return create_slider(widgets, parent, id, label, initial_value, num_type, precision, min, max, step, decimal_separator, thousands_separator, onchange, args, css)
end

# Selectbox
#-----------
function create_selectbox(
    widgets::Dict{String, Widget},
    parent::Dict,
    user_id::Any,
    label::String,
    options::Union{Vector, Tuple},
    initial_value::Union{String, Number, Vector, Tuple, Nothing},
    multiple::Bool,
    placeholder::Union{String, Nothing},
    onchange::Function,
    args::Union{Vector, Tuple},
    css::Dict
)::Union{String, Number, Vector, Tuple, Nothing}

    # Input validation
    #---------------------

    # onchange validation
    if !function_accepts_arg_count(onchange, length(args))
        throw(InvalidArgument(@named(onchange), "`onchange` should accept the same number of arguments passed in `args` ($(length(args)))."))
    end

    # options validation
    if isempty(options)
        throw(InvalidArgument(@named(options), "`options` can't be empty"))
    end

    if !all(x -> x isa Union{String, Number}, options)
        throw(InvalidArgument(@named(options), "`options` contains elements that are not String or Number"))
    end

    # Default value validation
    default_value = maybe_get_default_value(user_id)
    if !isnothing(default_value) && !ismissing(default_value)
        if !multiple
            if default_value isa Union{String, Number}
                if !(default_value in options)
                    throw(InvalidArgument(@named(default_value), "You tried to assign a default value to this selectbox that is not in the provided `options`."))
                end
            else
                throw(InvalidArgument(@named(default_value), "You tried to assign a default value to this selectbox that is not a String or Number."))
            end
        else
            if default_value isa Union{Vector, Tuple}
                for v in default_value
                    if !(v in options)
                        throw(InvalidArgument(@named(default_value), "You tried to assign a default value to this multiselect selectbox that contains entries that are not in the provided `options`."))
                    end
                end
            else
                throw(InvalidArgument(@named(default_value), "You tried to assign a default value to this multiselect selectbox that is not a Vector or Tuple."))
            end
        end
    end

    # Initial value validation
    if !isnothing(initial_value)
        if !multiple
            if initial_value isa Union{String, Number}
                if !(initial_value in options)
                    throw(InvalidArgument(@named(initial_value), "You tried to assign an initial value to this selectbox that is not in the provided `options`."))
                end
            else
                throw(InvalidArgument(@named(initial_value), "You tried to assign an initial value to this selectbox that is not a String or Number."))
            end
        else
            if initial_value isa Union{Vector, Tuple}
                for v in initial_value
                    if !(v in options)
                        throw(InvalidArgument(@named(initial_value), "You tried to assign an initial value to this multiselect selectbox that contains entries that are not in the provided `options`."))
                    end
                end
            else
                throw(InvalidArgument(@named(initial_value), "You tried to assign an initial value to this multiselect selectbox that is not a Vector or Tuple."))
            end
        end
    end

    props = Dict(
        "type" => "selectbox",
        "user_id" => user_id,
        "default_value" => default_value,
        "initial_value" => initial_value,
        "label" => label,
        "options" => options,
        "multiple" => multiple,
        "placeholder" => placeholder,
        "css" => css,
    )

    if props["placeholder"] == nothing
        if !isnothing(default_value) && !ismissing(default_value)
            if typeof(default_value) == String
                props["placeholder"] = default_value
            elseif typeof(default_value) <: Number
                props["placeholder"] = repr(default_value)
            else
                props["placeholder"] = join([replace(option, "\"" => "") for option in repr.(default_value)], ", ")
            end
        else
            props["placeholder"] = ""
        end
    end

    props["local_id"] = bytes2hex(sha256(JSON.json(props)))
    props["container_id"] = parent["id"]
    props["id"] = "$(props["container_id"])/$(props["local_id"])"

    push!(parent["children"], props)

    widget = nothing

    if haskey(widgets, props["id"])
        widget = widgets[props["id"]]
        widget.alive = true
    else
        widget = Widget()
        widget.kind = WidgetKind_Selectbox
        widget.id = props["id"]
        widget.fragment_id = top_fragment().id
        widget.user_id = props["user_id"]
        widget.value = initial_value
        widget.onchange = onchange
        widget.args = collect(args)
        widgets[props["id"]] = widget
    end

    props["value"] = widget.value
    widget.props = props

    return coalesce(widget.value, default_value)
end

"""
# selectbox

Display a select box (dropdown) widget.

### Function Signature

```julia
function selectbox(
    label        ::String,
    options      ::Union{Vector, Tuple};
    initial_value::Union{String, Number, Vector, Tuple, Nothing}=nothing,
    id           ::Any                    =nothing,
    multiple     ::Bool                   =false,
    show_label   ::Bool                   =true,
    placeholder  ::Union{String, Nothing} =nothing,
    fill_width   ::Bool                   =false,
    onchange     ::Function               =()->(),
    args         ::Union{Vector, Tuple}   =Vector(),
    css          ::Dict                   =Dict()
)::Union{String, Number, Vector, Tuple, Nothing}
```

 Argument        | Description
:------------------ |:-----------
 `label`        | A `String` to be displayed as the label for the select box. It can contain HTML.
 `options`      | A `Vector` or `Tuple` of selectable options. Each selectable option should be either a `String` or a `Real`, and will be displayed using its `String` representation.
 `initial_value`| The value(s) that should be initially selected. If `multiple` is `false` (default), this should be a `String` or `Number` in `options`. Otherwise, the value should be a `Vector` or `Tuple` of `String`s or `Number`s in `options`.
 `id`           | An optional `String` identifier for the widget. If provided, it is used to uniquely identify the widget so you can reference it in other functions, like [`get_value()`](/docs/version/latest/api-reference/interface-elements/get_value) and [`set_value()`](/docs/version/latest/api-reference/interface-elements/get_value#setvalue).
 `multiple`     | A `Bool` indicating whether multiple options can be selected. Default: `false`.
 `show_label`   | A `Bool` indicating whether the label should be displayed. Default: `true`.
 `placeholder`  | A `String` shown as placeholder text when the selectbox is empty.
 `fill_width`   | A `Bool` indicating whether the select box should expand to fill the available horizontal space. Default: `false`.
 `onchange`     | A callback `Function`. This function is called when the selected value changes, before the app script is rerun.
 `args`         | A `Vector` or `Tuple` of arguments that will be passed to the `onchange` callback function.
 `css`          | A `Dict` of additional CSS properties applied to the select box element.

### Return Value

The currently selected value(s). If `multiple` is `false`, this is either a `String`/`Real` value in `options` or `nothing`. If `multiple` is `true`, this is either a `Vector`/`Tuple` of selected values or `nothing`.

### Example

See [Avatar Creator](https://magic.coisasdodavi.net/examples/avatar) and
[Probability Viewer](https://magic.coisasdodavi.net/examples/probability-density).
"""
function selectbox(
    label        ::String,
    options      ::Union{Vector, Tuple};
    initial_value::Union{String, Number, Vector, Tuple, Nothing}=nothing,
    id           ::Any                    =nothing,
    multiple     ::Bool                   =false,
    show_label   ::Bool                   =true,
    placeholder  ::Union{String, Nothing} =nothing,
    fill_width   ::Bool                   =false,
    onchange     ::Function               =()->(),
    args         ::Union{Vector, Tuple}   =Vector(),
    css          ::Dict                   =Dict()
)::Union{String, Number, Vector, Tuple, Nothing}

    task = ensure_app_task_exists()
    parent = top_container()
    widgets = task.session.widgets

    container_css = Dict()
    set_css_to_achieve_layout(container_css, parent, fill_width, false)

    if !isempty(label) && show_label
        col = column(gap="0.3em", css=container_css)
        col.html("label", label, css=Dict("font-size" => "0.9rem"))
        parent = col.container
    end

    set_css_to_achieve_layout(css, parent, fill_width, false)

    return create_selectbox(widgets, parent, id, label, options, initial_value, multiple, placeholder, onchange, args, css)
end

# Color Picker
#-------------------
function create_color_picker(
    widgets::Dict{String, Widget},
    parent::Dict,
    user_id::Any,
    label::String,
    initial_value::Union{String, Nothing},
    onchange::Function,
    args::Union{Vector, Tuple},
    css::Dict
)::String

    # Input validation
    #----------------------

    # onchange validation
    if !function_accepts_arg_count(onchange, length(args))
        throw(InvalidArgument(@named(onchange), "`onchange` should accept the same number of arguments passed in `args` ($(length(args)))."))
    end

    default_value = maybe_get_default_value(user_id)
    if !ismithing(default_value)
        if default_value isa String
            normalized = normalize_html_color(default_value)
            if isnothing(normalized)
                throw(InvalidArgument(@named(default_value), "Not a valid hexadecimal color."))
            end
            default_value = normalized
        else
            throw(InvalidArgument(@named(default_value), "You tried to provide to a color_picker a default_value that is not a String."))
        end
    end

    if !isnothing(initial_value)
        normalized = normalize_html_color(initial_value)
        if isnothing(normalized)
            throw(InvalidArgument(@named(initial_value), "Not a valid hexadecimal color."))
        end
        initial_value = normalized
    else
        initial_value = coalesce(default_value, "#808080")
    end

    props = Dict(
        "type" => "color_picker",
        "user_id" => user_id,
        "default_value" => default_value,
        "initial_value" => initial_value,
        "label" => label,
        "css" => css,
    )

    props["local_id"] = bytes2hex(sha256(JSON.json(props)))
    props["container_id"] = parent["id"]
    props["id"] = "$(props["container_id"])/$(props["local_id"])"

    push!(parent["children"], props)

    widget = nothing

    if haskey(widgets, props["id"])
        widget = widgets[props["id"]]
        widget.alive = true
    else
        widget = Widget()
        widget.kind = WidgetKind_ColorPicker
        widget.id = props["id"]
        widget.user_id = props["user_id"]
        widget.fragment_id = top_fragment().id
        widget.value = props["initial_value"]
        widget.onchange = onchange
        widget.args = collect(args)
        widgets[props["id"]] = widget
    end

    props["value"] = widget.value
    widget.props = props

    return widget.value
end

"""
# color_picker

Display a color picker input widget.

### Function Signature

```julia
function color_picker(
    label           ::String;
    initial_value   ::Union{String, Nothing}    =nothing,
    id              ::Any                       =nothing,
    show_label      ::Bool                      =true,
    fill_width      ::Bool                      =false,
    onchange        ::Function                  =()->(),
    args            ::Union{Vector, Tuple}      =Vector(),
    css             ::Dict                      =Dict()
)::String
```

 Argument        | Description
:---------------- |:-------------
 `label`       | A `String` used as the label for the color picker.
 `initial_value`    | Either a `String` specifying the initial hexadecimal color value of the input, or `nothing` (default). If `nothing` is provided, the initial value will be the default value previously set with [`set_default_value()`](/docs/version/latest/api-reference/interface-elements/get_value#setdefaultvalue), if any. Otherwise, the widget will be initialized with black ("#000000").
 `id`          | An optional identifier for the widget. If provided, it is used to uniquely identify the widget so you can reference it in other functions, like [`get_value()`](/docs/version/latest/api-reference/interface-elements/get_value) and [`set_value()`](/docs/version/latest/api-reference/interface-elements/get_value#setvalue).
 `show_label`   | A `Bool` indicating whether the label should be displayed. Default: `true`.
 `fill_width`   | A `Bool` indicating whether the select box should expand to fill the available horizontal space. Default: `false`.
 `onchange`     | A callback `Function`. This function is called when the selected color changes, before the app script is rerun.
 `args`         | A `Vector` or `Tuple` of arguments that will be passed to the `onchange` callback function.
 `css`         | A `Dict` of additional CSS properties to apply to the color picker widget.

### Return Value

Returns the currently selected color value as a `String` in a hexadecimal format
such as `"#ff0000"`.

### Examples

See [Avatar Creator](https://magic.coisasdodavi.net/examples/avatar).
"""
function color_picker(
    label           ::String;
    initial_value   ::Union{String, Nothing}    =nothing,
    id              ::Any                       =nothing,
    show_label      ::Bool                      =true,
    fill_width      ::Bool                      =false,
    onchange        ::Function                  =()->(),
    args            ::Union{Vector, Tuple}      =Vector(),
    css             ::Dict                      =Dict()
)::String

    task = ensure_app_task_exists()
    parent = top_container()
    widgets = task.session.widgets

    container_css = Dict()
    set_css_to_achieve_layout(container_css, parent, fill_width, false)

    if !isempty(label) && show_label
        col = column(gap="0.3em", css=container_css)
        col.html("label", label, css=Dict("font-size" => "0.9rem"))
        parent = col.container
        if !haskey(css, "align-self") && !haskey(css, "width")
            css["align-self"] = "stretch"
            css["width"] = "initial"
        end
    end

    set_css_to_achieve_layout(css, parent, fill_width, false)

    return create_color_picker(widgets, parent, id, label, initial_value, onchange, args, css)
end

# Checkbox
#-----------
function create_checkboxes(
    widgets::Dict{String, Widget},
    parent::Dict,
    user_id::Any,
    label::String,
    options::Union{Vector, Tuple},
    initial_value::Union{Vector, Tuple, Nothing},
    multiple::Bool,
    onchange::Function,
    args::Vector
)::Union{Bool, Vector, Tuple}

    # Input validation
    #--------------------

    # onchange validation
    if !function_accepts_arg_count(onchange, length(args))
        throw(InvalidArgument(@named(onchange), "`onchange` should accept the same number of arguments passed in `args` ($(length(args)))."))
    end

    # options validation
    if isempty(options)
        throw(InvalidArgument(@named(options), "`options` can't be empty"))
    end

    if !all(x -> x isa Union{String, Number}, options)
        throw(InvalidArgument(@named(options), "`options` contains elements that are not String or Number"))
    end

    # Default value validation
    default_value = maybe_get_default_value(user_id)
    if !isnothing(default_value) && !ismissing(default_value)
        if !multiple
            if !(default_value isa Bool)
                throw(InvalidArgument(@named(default_value), "You tried to assign a default value to this checkbox that is not a Bool."))
            end
        else
            if default_value isa Union{Vector, Tuple}
                for v in default_value
                    if !(v in options)
                        throw(InvalidArgument(@named(default_value), "You tried to assign a default value to this checkboxes that contains entries that are not in the provided `options`."))
                    end
                end
            else
                throw(InvalidArgument(@named(default_value), "You tried to assign a default value to this checkboxes that is not a Vector or Tuple."))
            end
        end
    end

    # Initial value validation
    if !isnothing(initial_value)
        for v in initial_value
            if !(v in options)
                if multiple
                    throw(InvalidArgument(@named(initial_value), "You tried to assign an initial value to this checkboxes that contains entries that are not in the provided `options`."))
                else
                    # UNREACHABLE: this should never happen because this is an internal function,
                    # so we are the ones setting an invalid parameter to initial_value.
                    throw(InvalidArgument(@named(initial_value), "We tried to assign an initial value to this checkbox that is not a valid option. This is a Magic.jl bug, please report."))
                end
            end
        end
    end

    props = Dict(
        "type" => "checkboxes",
        "label" => label,
        "options" => options,
        "initial_value" => initial_value,
        "multiple" => multiple,
        "user_id" => user_id,
    )

    if isnothing(props["initial_value"])
        if !isnothing(default_value) && !ismissing(default_value)
            if multiple
                props["initial_value"] = default_value
            else
                props["initial_value"] = default_value ? [label] : []
            end
        else
            props["initial_value"] = []
        end
    end

    props["local_id"] = bytes2hex(sha256(JSON.json(props)))
    props["container_id"] = parent["id"]
    props["id"] = "$(props["container_id"])/$(props["local_id"])"

    push!(parent["children"], props)

    widget = nothing

    if haskey(widgets, props["id"])
        widget = widgets[props["id"]]
        widget.alive = true
    else
        widget = Widget()
        widget.kind = WidgetKind_Checkboxes
        widget.id = props["id"]
        widget.user_id = props["user_id"]
        widget.fragment_id = top_fragment().id
        if multiple
            widget.value = props["initial_value"]
        else
            widget.value = (length(props["initial_value"]) > 0)
        end
        widget.onchange = onchange
        widget.args = args
        widgets[props["id"]] = widget
    end

    props["value"] = widget.value
    widget.props = props

    return widget.value
end

"""
# checkbox

Display a checkbox widget.

### Function Signature

```julia
function checkbox(
    label        ::String;
    id           ::Any                  =nothing,
    initial_value::Union{Bool, Nothing} =nothing,
    onchange     ::Function             =()->(),
    args         ::Vector               =Vector()
)::Bool
```

 Argument          | Description
:------------------ |:-----------
 `label`           | A `String` to be displayed next to the checkbox. It can contain HTML.
 `id`              | An optional identifier for the checkbox. If provided, it is used to uniquely identify the widget so you can reference it in other functions, like [`get_value()`](/docs/version/latest/api-reference/interface-elements/get_value) and [`set_value()`](/docs/version/latest/api-reference/interface-elements/get_value#setvalue).
 `initial_value`   | The checkbox initial value. If `nothing`, the default value set with [`set_default_value()`](/docs/version/latest/api-reference/interface-elements/get_value#setdefaultvalue) will be used, if any; otherwise, the initial value will be `false`.
 `onchange`        | A callback `Function`. This function is called when the checkbox value changes, before the app script is rerun.
 `args`            | A `Vector` of arguments that will be passed to the `onchange` callback function.

### Return Value

The current value of the checkbox (`true` if checked, `false` otherwise).

### Example

See [To-do list](https://magic.coisasdodavi.net/examples/todo).
"""
function checkbox(
    label        ::String;
    id           ::Any                  =nothing,
    initial_value::Union{Bool, Nothing} =nothing,
    onchange     ::Function             =()->(),
    args         ::Vector               =Vector()
)::Bool

    task = ensure_app_task_exists()
    widgets = task.session.widgets

    init_value = nothing

    if !isnothing(initial_value)
        init_value = initial_value ? Union{String, Number}[label] : Union{String, Number}[]
    end

    return create_checkboxes(widgets, top_container(), id, label, Union{String, Number}[label], init_value, false, onchange, args)
end

"""
# checkboxes

Display a checkbox group widget.

### Function Signature

```julia
function checkboxes(
    label        ::String,
    options      ::Union{Vector, Tuple};
    id           ::Any                              =nothing,
    show_label   ::Bool                             =true,
    horizontal   ::Bool                             =false,
    initial_value::Union{Vector, Tuple, Nothing}    =nothing,
    onchange     ::Function                         =()->(),
    args         ::Vector                           =Vector()
)::Union{Vector, Tuple}
```

 Argument          | Description
:------------------ |:-----------
 `label`           | A `String` to be displayed as the label for the checkbox group. It can contain HTML.
 `options`         | A `Vector` or `Tuple` of selectable options. Each selectable option should be either a `String` or a `Real`, and will be displayed using its `String` representation.
 `id`              | An optional identifier for the checkbox. If provided, it is used to uniquely identify the widget so you can reference it in other functions, like [`get_value()`](/docs/version/latest/api-reference/interface-elements/get_value) and [`set_value()`](/docs/version/latest/api-reference/interface-elements/get_value#setvalue).
 `show_label`      | A `Bool` indicating whether the label should be displayed. Default: `true`.
 `horizontal`      | A `Bool` indicating whether the checkboxes should be placed side by side (`true`) or stacked vertically (`false`). Default: `false`.
 `initial_value`   | Either a `Vector`/`Tuple` indicating which options in `options` should be initially checked, or `nothing`. If `nothing`, the default value set with [`set_default_value()`](/docs/version/latest/api-reference/interface-elements/get_value#setdefaultvalue) will be used, if any; otherwise, the initial value will be an empty `Vector`.
 `onchange`        | A callback `Function`. This function is called when the checkbox value changes, before the app script is rerun.
 `args`            | A `Vector` of arguments that will be passed to the `onchange` callback function.

### Return Value

A `Vector`/`Tuple` indicating which options in `options` are checked.

### Example

See [Seattle Weather](https://magic.coisasdodavi.net/examples/seattle-weather).
"""
function checkboxes(
    label        ::String,
    options      ::Union{Vector, Tuple};
    id           ::Any                              =nothing,
    show_label   ::Bool                             =true,
    horizontal   ::Bool                             =false,
    initial_value::Union{Vector, Tuple, Nothing}    =nothing,
    onchange     ::Function                         =()->(),
    args         ::Vector                           =Vector()
)::Union{Vector, Tuple}

    task = ensure_app_task_exists()
    widgets = task.session.widgets

    options_container = nothing

    if !isempty(label) && show_label
        col = column(gap="0.3em")
        col.html("label", label, css=Dict("font-size" => "0.9rem", "margin-bottom" => "0.5em"))
        options_container = horizontal ? col.row() : col.column()
    else
        options_container = horizontal ? row() : column()
    end

    return create_checkboxes(widgets, options_container.container, id, label, options, initial_value, true, onchange, args)
end

"""
# choices

Display a group of connected buttons from which the user can select one option
or, if `multiple` is `true`, several options. It works like a
[`radio()`](/docs/version/latest/api-reference/interface-elements/radio) or
[`checkboxes()`](/docs/version/latest/api-reference/interface-elements/checkboxes)
group, displayed as a segmented control.

### Function Signature

```julia
function choices(
    label        ::String,
    options      ::Union{Vector, Tuple};
    id           ::Any                              =nothing,
    show_label   ::Bool                             =true,
    horizontal   ::Bool                             =true,
    multiple     ::Bool                             =false,
    allow_nothing::Bool                             =true,
    initial_value::Union{Vector, Tuple, AbstractString, Real, Nothing}    =nothing,
    onchange     ::Function                         =()->(),
    args         ::Vector                           =Vector()
)::Union{AbstractVector, Tuple, String, Number, Nothing}
```

 Argument          | Description
:------------------ |:-----------
 `label`           | A `String` to be displayed as the label for the group. It can contain HTML.
 `options`         | A `Vector` or `Tuple` of selectable options. Each selectable option should be either a `String` or a `Real`, and will be displayed using its `String` representation.
 `id`              | An optional identifier for the widget. If provided, it is used to uniquely identify the widget so you can reference it in other functions, like [`get_value()`](/docs/version/latest/api-reference/interface-elements/get_value) and [`set_value()`](/docs/version/latest/api-reference/interface-elements/get_value#setvalue).
 `show_label`      | A `Bool` indicating whether the label should be displayed. Default: `true`.
 `horizontal`      | A `Bool` indicating whether the options should be placed side by side (`true`) or stacked vertically (`false`). Default: `true`.
 `multiple`        | A `Bool` indicating whether the user can select more than one option. Default: `false`.
 `allow_nothing`   | Only used when `multiple` is `false`. A `Bool` indicating whether the widget can have no option selected, in which case its value is `nothing`. If `true`, the user can click on the selected option to deselect it, and calling [`set_value()`](/docs/version/latest/api-reference/interface-elements/get_value#setvalue) with `nothing` deselects all options. If `false`, calling `set_value()` with `nothing` selects the first option in `options`. Default: `true`.
 `initial_value`   | If `multiple` is `false`, the option that should be initially selected. If `multiple` is `true`, a `Vector`/`Tuple` of the options that should be initially selected. If `nothing` (default), the default value set with [`set_default_value()`](/docs/version/latest/api-reference/interface-elements/get_value#setdefaultvalue) will be used, if any. Otherwise, if `multiple` is `true`, no option will be selected; if `multiple` is `false`, no option will be selected if `allow_nothing` is `true`, and the first option in `options` will be selected if it is `false`.
 `onchange`        | A callback `Function`. This function is called when the selection changes, before the app script is rerun.
 `args`            | A `Vector` of arguments that will be passed to the `onchange` callback function.

### Return Value

If `multiple` is `false`, the selected option, or `nothing` if no option is
selected (only possible when `allow_nothing` is `true`). If `multiple` is
`true`, a `Vector`/`Tuple` of the selected options.
"""
function choices(
    label        ::String,
    options      ::Union{Vector, Tuple};
    id           ::Any                              =nothing,
    show_label   ::Bool                             =true,
    horizontal   ::Bool                             =true,
    multiple     ::Bool                             =false,
    allow_nothing::Bool                             =true,
    initial_value::Union{Vector, Tuple, AbstractString, Real, Nothing}    =nothing,
    onchange     ::Function                         =()->(),
    args         ::Vector                           =Vector()
)::Union{AbstractVector, Tuple, String, Number, Nothing}

    task = ensure_app_task_exists()
    widgets = task.session.widgets

    options_container = nothing
    attr = Dict("class" => "mg-segmented-control mg-$(horizontal ? "horizontal" : "vertical")")
    css = Dict("flex-wrap" => "wrap")

    if !isempty(label) && show_label
        col = column(gap="0.3em")
        col.html("label", label, css=Dict("font-size" => "0.9rem"))
        options_container = horizontal ? col.row(gap=".4em 0px", attributes=attr, css=css) : col.column(align_items="stretch", gap="0px", attributes=attr)
    else
        options_container = horizontal ? row(gap=".4em 0px", attributes=attr, css=css) : column(align_items="stretch", gap="0px", attributes=attr)
    end

    if multiple
        return create_checkboxes(widgets, options_container.container, id, label, options, initial_value, true, onchange, args)
    else
        return create_radio(widgets, options_container.container, id, label, options, initial_value, allow_nothing, onchange, args)
    end
end

# Radio
#-----------
function create_radio(
    widgets::Dict{String, Widget},
    parent::Dict,
    user_id::Any,
    label::String,
    options::Union{AbstractVector, Tuple},
    initial_value::Union{String, Number, Nothing},
    allow_nothing::Bool,
    onchange::Function,
    args::Union{AbstractVector, Tuple}
)::Union{String, Number, Nothing}

    # Input validation
    #----------------------
    if !function_accepts_arg_count(onchange, length(args))
        throw(InvalidArgument(@named(onchange), "`onchange` should accept the same number of arguments passed in `args` ($(length(args)))."))
    end

    if isempty(options)
        throw(InvalidArgument(@named(options), "`options` can't be empty."))
    end

    if !all(entry -> entry isa Union{String, Number}, options)
        throw(InvalidArgument(@named(options), "`options` contains elements that are not String or Number."))
    end

    default_value = maybe_get_default_value(user_id)
    if !isnothing(default_value) && !ismissing(default_value)
        if !(default_value isa Union{String, Number})
            throw(InvalidArgument(@named(default_value), "You tried to assign a default value to this radio that is not a String or Number."))
        end
        if !(default_value in options)
            throw(InvalidArgument(@named(default_value), "You tried to assign a default value to this radio that is not one of the possible radio values provided in `options`."))
        end
    end

    if !isnothing(initial_value)
        if !(initial_value in options)
            throw(InvalidArgument(@named(initial_value), "You tried to assign an initial value to this radio that is not one of the possible radio values provided in `options`."))
        end
    end

    props = Dict(
        "type" => "radio",
        "label" => label,
        "options" => options,
        "user_id" => user_id,
        "initial_value" => initial_value,
        "allow_nothing" => allow_nothing,
    )

    if isnothing(props["initial_value"])
        props["initial_value"] = coalesce(default_value, allow_nothing ? nothing : options[1])
    end

    props["local_id"] = bytes2hex(sha256(JSON.json(props)))
    props["container_id"] = parent["id"]
    props["id"] = "$(props["container_id"])/$(props["local_id"])"

    push!(parent["children"], props)

    widget = nothing

    if haskey(widgets, props["id"])
        widget = widgets[props["id"]]
        widget.alive = true
    else
        widget = Widget()
        widget.kind = WidgetKind_Radio
        widget.id = props["id"]
        widget.user_id = props["user_id"]
        widget.fragment_id = top_fragment().id
        widget.value = props["initial_value"]
        widget.onchange = onchange
        widget.args = collect(args)
        widgets[props["id"]] = widget
    end

    props["value"] = widget.value
    widget.props = props

    return widget.value
end

"""
# radio

Display a radio button group widget.

### Function Signature

```julia
function radio(
    label           ::String,
    options         ::Union{AbstractVector, Tuple};
    id              ::Any                               =nothing,
    show_label      ::Bool                              =true,
    horizontal      ::Bool                              =false,
    initial_value   ::Union{String, Number, Nothing}    =nothing,
    allow_nothing   ::Bool                              =false,
    onchange        ::Function                          =()->(),
    args            ::Union{AbstractVector, Tuple}      =Vector()
)::Union{String, Number, Nothing}
```

 Argument           | Description
:------------------  |:-----------
 `label`            | A `String` to be displayed as the label for the radio button group. It can contain HTML.
 `options`          | An `AbstractVector` or `Tuple` of selectable values. Each element represents one radio option and will be displayed using its string representation.
 `id`              | An optional identifier for the widget. If provided, it is used to uniquely identify the widget so you can reference it in other functions, like [`get_value()`](/docs/version/latest/api-reference/interface-elements/get_value) and [`set_value()`](/docs/version/latest/api-reference/interface-elements/get_value#setvalue).
 `show_label`       | A `Bool` indicating whether the label should be displayed. Default: `true`.
 `horizontal`       | A `Bool` indicating whether the radio options should be placed side by side (`true`) or stacked vertically (`false`). Default: `false`.
 `initial_value`    | The value that should be initially selected. If provided, it should match one of the values in `options`. If `nothing` (default), the default value set with [`set_default_value()`](/docs/version/latest/api-reference/interface-elements/get_value#setdefaultvalue) will be selected if one was provided. Otherwise, no option will be selected if `allow_nothing` is `true`, and the first option in `options` will be selected if it is `false`.
 `allow_nothing`    | A `Bool` indicating whether the radio can have no option selected, in which case its value is `nothing`. If `true`, the user can click on the selected option to deselect it, and calling [`set_value()`](/docs/version/latest/api-reference/interface-elements/get_value#setvalue) with `nothing` deselects all options. If `false`, calling `set_value()` with `nothing` selects the first option in `options`. Default: `false`.
 `onchange`         | A callback `Function`. This function is called when the selected value changes, before the app script is rerun.
 `args`             | A `Vector` or `Tuple` of arguments that will be passed to the `onchange` callback function.

### Return Value

The currently selected value from `options`, or `nothing` if no option is selected (only possible when `allow_nothing` is `true`).
"""
function radio(
    label           ::String,
    options         ::Union{AbstractVector, Tuple};
    id              ::Any                               =nothing,
    show_label      ::Bool                              =true,
    horizontal      ::Bool                              =false,
    initial_value   ::Union{String, Number, Nothing}    =nothing,
    allow_nothing   ::Bool                              =false,
    onchange        ::Function                          =()->(),
    args            ::Union{AbstractVector, Tuple}      =Vector()
)::Union{String, Number, Nothing}

    task = ensure_app_task_exists()
    widgets = task.session.widgets

    options_container = nothing

    if !isempty(label) && show_label
        col = column(gap="0.3em")
        col.html("label", label, css=Dict("font-size" => "0.9rem", "margin-bottom" => "0.5em"))
        options_container = horizontal ? col.row() : col.column()
    else
        options_container = horizontal ? row() : column()
    end

    return create_radio(widgets, options_container.container, id, label, options, initial_value, allow_nothing, onchange, args)
end

# Cycle Button
#--------------
function create_cycle_button(
    widgets         ::Dict{String, Widget},
    parent          ::Dict,
    user_id         ::Union{AbstractString, Nothing},
    options         ::Union{AbstractVector, Tuple},
    labels          ::Union{AbstractVector, Tuple, Nothing},
    initial_value   ::Union{AbstractString, Nothing},
    style           ::AbstractString,
    onchange        ::Function,
    args            ::Union{AbstractVector, Tuple},
    css             ::AbstractDict,
)::String

    # Input validation
    #----------------------
    assert_string_in_list(@named(style), ("primary", "secondary", "naked"))

    if !function_accepts_arg_count(onchange, length(args))
        throw(InvalidArgument(@named(onchange), "`onchange` should accept the same number of arguments passed in `args` ($(length(args)))."))
    end

    if isempty(options)
        throw(InvalidArgument(@named(options), "`options` can't be empty."))
    end

    if !all(entry -> entry isa AbstractString, options)
        throw(InvalidArgument(@named(options), "`options` contains elements that are not String."))
    end

    if !allunique(options)
        throw(InvalidArgument(@named(options), "`options` contains duplicated elements."))
    end

    if !isnothing(labels)
        if length(labels) != length(options)
            throw(InvalidArgument(@named(labels), "`labels` should have the same length as `options` ($(length(options)))."))
        end

        if !all(entry -> entry isa AbstractString, labels)
            throw(InvalidArgument(@named(labels), "`labels` contains elements that are not String."))
        end
    end

    default_value = maybe_get_default_value(user_id)
    if !isnothing(default_value) && !ismissing(default_value)
        if !(default_value isa AbstractString)
            throw(InvalidArgument(@named(default_value), "You tried to assign a default value to this cycle_button that is not a String."))
        end
        if !(default_value in options)
            throw(InvalidArgument(@named(default_value), "You tried to assign a default value to this cycle_button that is not one of the values provided in `options`."))
        end
    end

    if !isnothing(initial_value)
        if !(initial_value in options)
            throw(InvalidArgument(@named(initial_value), "You tried to assign an initial value to this cycle_button that is not one of the values provided in `options`."))
        end
    end

    props = Dict(
        "type" => "cycle_button",
        "user_id" => user_id,
        "options" => options,
        "labels" => isnothing(labels) ? options : labels,
        "initial_value" => initial_value,
        "style" => style,
        "css" => css,
    )

    if isnothing(props["initial_value"])
        props["initial_value"] = coalesce(default_value, options[1])
    end

    props["local_id"] = bytes2hex(sha256(JSON.json(props)))
    props["container_id"] = parent["id"]
    props["id"] = "$(props["container_id"])/$(props["local_id"])"

    push!(parent["children"], props)

    widget = nothing

    if haskey(widgets, props["id"])
        widget = widgets[props["id"]]
        widget.alive = true
    else
        widget = Widget()
        widget.kind = WidgetKind_CycleButton
        widget.id = props["id"]
        widget.user_id = props["user_id"]
        widget.fragment_id = top_fragment().id
        widget.value = props["initial_value"]
        widget.onchange = onchange
        widget.args = collect(args)
        widgets[props["id"]] = widget
    end

    props["value"] = widget.value
    widget.props = props

    return widget.value
end

"""
# cycle\\_button

Display a button that cycles through a list of options. Each click selects the
next option, going back to the first one after the last.

### Function Signature

```julia
function cycle_button(
    options         ::Union{AbstractVector, Tuple};
    labels          ::Union{AbstractVector, Tuple, Nothing} =nothing,
    id              ::Union{AbstractString, Nothing}        =nothing,
    initial_value   ::Union{AbstractString, Nothing}        =nothing,
    style           ::AbstractString                        ="secondary",
    fill_width      ::Bool                                  =false,
    onchange        ::Function                              =()->(),
    args            ::Union{AbstractVector, Tuple}          =[],
    css             ::AbstractDict                          =Dict(),
)::String
```

 Argument           | Description
:------------------  |:-----------
 `options`          | An `AbstractVector` or `Tuple` of `String`s. These are the possible values of the widget, in the order they are cycled through.
 `labels`           | An optional `AbstractVector` or `Tuple` of `String`s, with the same length as `options`, specifying what is displayed inside the button for each option. Labels can contain HTML. If `nothing` (default), the options themselves are displayed.
 `id`               | An optional `String` identifier for the widget. If provided, it is used to uniquely identify the widget so you can reference it in other functions, like [`get_value()`](/docs/version/latest/api-reference/interface-elements/get_value) and [`set_value()`](/docs/version/latest/api-reference/interface-elements/get_value#setvalue).
 `initial_value`    | The value that should be initially selected. If provided, it should match one of the values in `options`. If `nothing` (default), the default value set with [`set_default_value()`](/docs/version/latest/api-reference/interface-elements/get_value#setdefaultvalue) will be selected if one was provided. Otherwise, the first option in `options` will be selected.
 `style`            | A `String` specifying the predefined style to be applied to the button. Possible values: `primary`, `secondary` (default), or `naked`.
 `fill_width`       | A `Bool` indicating whether the button should expand to fill the available horizontal space. Default: `false`.
 `onchange`         | A callback `Function`. This function is called when the value changes, before the app script is rerun.
 `args`             | A `Vector` or `Tuple` of arguments that will be passed to the `onchange` callback function.
 `css`              | A `Dict` of additional CSS properties applied to the button element.

### Return Value

The currently selected value from `options`.

### Example

```julia
using Magic

mode = cycle_button(["light", "dark"], labels=["☀️ Light", "🌙 Dark"])
text("Current mode: \$(mode)")
```
"""
function cycle_button(
    options         ::Union{AbstractVector, Tuple};
    labels          ::Union{AbstractVector, Tuple, Nothing} =nothing,
    id              ::Union{AbstractString, Nothing}        =nothing,
    initial_value   ::Union{AbstractString, Nothing}        =nothing,
    style           ::AbstractString                        ="secondary",
    fill_width      ::Bool                                  =false,
    onchange        ::Function                              =()->(),
    args            ::Union{AbstractVector, Tuple}          =[],
    css             ::AbstractDict                          =Dict(),
)::String

    task = ensure_app_task_exists()
    widgets = task.session.widgets
    parent = top_container()

    css = Dict(css)
    set_css_to_achieve_layout(css, parent, fill_width, false)

    return create_cycle_button(widgets, parent, id, options, labels, initial_value, style, onchange, args, css)
end

# Image
#-----------
function get_file_sha256(path::AbstractString)
    open(path, "r") do io
        return bytes2hex(sha256(io))
    end
end

function create_image(widgets::Dict{String, Widget}, parent::Dict, src::String, width::Union{Number, Nothing}, height::Union{Number, Nothing}, css::Dict)::String
    props = Dict(
        "type" => "image",
        "src" => src,
        "width" => width,
        "height" => height,
        "css" => css,
    )

    props["local_id"] = bytes2hex(sha256(JSON.json(props)))
    props["container_id"] = parent["id"]
    props["id"] = "$(props["container_id"])/$(props["local_id"])"
    props["src"] = src

    push!(parent["children"], props)

    widget = nothing

    if haskey(widgets, props["id"])
        widget = widgets[props["id"]]
        widget.alive = true
    else
        widget = Widget()
        widget.kind = WidgetKind_Image
        widget.id = props["id"]
        widget.fragment_id = top_fragment().id
        widget.value = props["src"]
        widgets[props["id"]] = widget
    end

    props["value"] = widget.value
    widget.props = props

    return widget.value
end

"""
# image

Display an image.

### Function Signature

```julia
function image(
    src_or_path ::String;
    fill_width  ::Bool                      =false,
    max_width   ::String                    ="100%",
    width       ::Union{Number, Nothing}    =nothing,
    height      ::Union{Number, Nothing}    =nothing,
    css         ::Dict                      =Dict("height" => "auto")
)::String
```

 Argument          | Description
:------------------ |:-----------
 `src_or_path`    | A `String` representing either a URL or a local file path to the image source.<br/><br/>Only images inside `.Magic/served-files` and subdirectories can be served. If it is a static image that does not change across sessions, a good practice is to place it inside `.Magic/served-files/static/images`. If it is a generated image, e.g. a plot that changes across app reruns, a good practice is to place it inside `.Magic/served-files/cache`.<br/><br/>For the common situation of regenerating and serving a new image on each rerun, there is a helper function `gen_serveable_path(ext)` that generates a file path with a random name and with the given extension `ext` inside `.Magic/served-files/cache`. This function returns the path that you should use to save your image and then pass to `image()` to place it in the app.
 `fill_width`     | A `Bool` indicating whether the image should expand to fill the available horizontal space. Default: `false`.
 `max_width`      | A `String` specifying the maximum width of the image using a CSS value (for example, `"100%"` or `"600px"`). Default: `"100%"`.
 `width`          | An optional numeric width to be used as the `width` attribute of the `img` tag.
 `height`         | An optional numeric height to be used as the `height` attribute of the `img` tag.
 `css`            | A `Dict` of additional CSS properties applied to the `img` tag. By default, the height is set to `"auto"`.

### Return Value

A `String` containing the rendered HTML for the image.

### Examples

See [Image Filters](https://magic.coisasdodavi.net/examples/image-filters).
"""
function image(
    src_or_path ::String;
    fill_width  ::Bool                      =false,
    max_width   ::String                    ="100%",
    width       ::Union{Number, Nothing}    =nothing,
    height      ::Union{Number, Nothing}    =nothing,
    css         ::Dict                      =Dict("height" => "auto")
)::String

    task = ensure_app_task_exists()
    widgets = task.session.widgets

    if !haskey(css, "flex-grow") && !haskey(css, "width")
        set_css_to_achieve_layout(css, top_container(), fill_width, false)
    end

    css["height"] = "auto"

    if width != nothing && height != nothing && !haskey(css, "aspect-ratio")
        css["aspect-ratio"] = "$width / $height"
    end

    if !haskey(css, "max-width")
        css["max-width"] = max_width
    end

    if isfile(src_or_path)
        src_or_path = realpath(src_or_path)
        if !is_serveable_path(src_or_path)
            src_or_path = make_serveable_copy(src_or_path)
        end
    end

    src = serveable_url(src_or_path)

    return create_image(widgets, top_container(), src, width, height, css)
end

# Dataframe
#--------------------
function create_dataframe(
    widgets::Dict{String, Widget},
    parent::Dict,
    user_id::Any,
    data::DataFrame,
    column_config::Dict,
    precision::Integer,
    decimal_separator::String,
    thousands_separator::String,
    onchange::Function,
    args::Vector,
    css::Dict,
)::DataFrame

    props = Dict(
        "type" => "dataframe",
        "data_ptr" => repr(pointer_from_objref(data)),
        "column_config" => column_config,
        "precision" => precision,
        "decimal_separator" => decimal_separator,
        "thousands_separator" => thousands_separator,
        "user_id" => user_id,
        "css" => css,
    )

    props["local_id"] = bytes2hex(sha256(JSON.json(props)))
    props["container_id"] = parent["id"]
    props["id"] = "$(props["container_id"])/$(props["local_id"])"

    push!(parent["children"], props)

    widget = nothing

    if haskey(widgets, props["id"])
        widget = widgets[props["id"]]
        widget.alive = true
    else
        widget = Widget()
        widget.kind = WidgetKind_DataFrame
        widget.id = props["id"]
        widget.fragment_id = top_fragment().id
        widget.user_id = props["user_id"]
        widget.onchange = onchange
        widget.args = args
        widget.value = data
        widgets[props["id"]] = widget
        props["initial_value"] = Tables.collect(Tables.rowtable(data))
    end

    widget.props = props

    return widget.value
end

"""
# dataframe

Display a `DataFrame` from package [`DataFrames.jl`](https://dataframes.juliadata.org/stable/).

### Function Signature

```julia
function dataframe(
    data                ::DataFrame;
    column_config       ::Dict                      =Dict(),
    editable            ::Bool                      =false,
    fill_height         ::Bool                      =false,
    height              ::Union{String, Nothing}    =nothing,
    max_height          ::Union{String, Nothing}    =nothing,
    precision           ::Int                       =1,
    decimal_separator   ::String                    =".",
    thousands_separator ::String                    ="",
    id                  ::Union{String, Nothing}    =nothing,
    onchange            ::Function                  =()->(),
    args                ::Vector                    =Vector()
)::DataFrame
```

 Argument     | Description
:------------------ |:-----------
 `data`      | A `DataFrame` to be displayed.
 `column_config` | A `Dict` used to configure column behavior and appearance. Each entry of this `Dict` should be a column name paired with a `Dict` of configurations. These are the supported configuration options: <ul><li>`"editable"`: A `Bool`. If `true`, the cells of the column will be editable (double-click to edit). Default: `false`.</li><li>`"required"`: A `Bool` indicating wether a valid non-empty value is required. Default: `false`.</li></ul>
 `editable`  | A `Bool`. If `true`, the cells of all columns will be editable (double-click to edit). Can be overridden per column through the `"editable"` option of `column_config`. Default: `false`.
 `fill_height` | A `Bool` indicating whether the table should expand to fill the available vertical space. Default: `false`.
 `height`    | An optional `String` specifying the height of the table using a CSS value (for example, `"400px"`). If `nothing` (default), the table grows to fit its content.
 `max_height` | An optional `String` specifying the maximum height of the table using a CSS value (for example, `"300px"`). If the content exceeds this height, the table becomes scrollable.
 `precision` | An `Int` specifying how many decimal places should be displayed in floating point columns. Can be overridden per column through the `"precision"` option of `column_config`. Default: `1`.
 `decimal_separator` | A `String` specifying the character that should be used as decimal separator. Default: `"."`.
 `thousands_separator` | A `String` specifying the character that should be used as thousands separator. Default: `""`.
 `id`              | An optional identifier for the widget. If provided, it is used to uniquely identify the widget so you can reference it in other functions, like [`get_value()`](/docs/version/latest/api-reference/interface-elements/get_value) and [`set_value()`](/docs/version/latest/api-reference/interface-elements/get_value#setvalue).
 `onchange`        | A callback `Function`. This function is called when any cell value changes, before the app script is rerun.
 `args`            | A `Vector` of arguments that should be passed to the `onchange` callback function.

### Return Value

The same `DataFrame` used as input (`data`).

### Example

The example below displays a `DataFrame` with two columns with different types
and makes the column `Age` editable:

```julia
data = DataFrame(
    Name = String["Ana", "Bob", "Carl"],
    Age  = Number[21, 23, 33]
)

dataframe(
    data,
    column_config=Dict(
        "Age" => Dict("editable" => true)
    )
)
```
"""
function dataframe(
    data                ::DataFrame;
    column_config       ::Dict                      =Dict(),
    editable            ::Bool                      =false,
    fill_height         ::Bool                      =false,
    height              ::Union{String, Nothing}    =nothing,
    max_height          ::Union{String, Nothing}    =nothing,
    precision           ::Int                       =1,
    decimal_separator   ::String                    =".",
    thousands_separator ::String                    ="",
    id                  ::Union{String, Nothing}    =nothing,
    onchange            ::Function                  =()->(),
    args                ::Vector                    =Vector()
)::DataFrame

    task = ensure_app_task_exists()
    widgets = task.session.widgets

    cc = Dict()

    for column_name in names(data)
        cc[column_name] = Dict()
        cc[column_name]["name"] = column_name
        cc[column_name]["editable"] = editable

        if column_name in keys(column_config)
            merge!(cc[column_name], column_config[column_name])
        end

        column_type = eltype(data[:, column_name])
        cc[column_name]["julia_type"] = column_type

        if !haskey(cc[column_name], "type")
            if has_subtype(column_type, AbstractString)
                cc[column_name]["type"] = "String"
                cc[column_name]["julia_type"] = matching_subtype(column_type, AbstractString)
            elseif has_subtype(column_type, AbstractFloat)
                cc[column_name]["type"] = "Float"
                cc[column_name]["julia_type"] = matching_subtype(column_type, AbstractFloat)

                if !haskey(cc[column_name], "precision")
                    cc[column_name]["precision"] = precision
                end
            elseif column_type <: Union{Bool, Nothing}
                cc[column_name]["type"] = "Bool"
                cc[column_name]["julia_type"] = Bool
            elseif has_subtype(column_type, Integer)
                cc[column_name]["type"] = "Integer"
                cc[column_name]["julia_type"] = matching_subtype(column_type, Integer)
                cc[column_name]["precision"] = 0
            elseif has_subtype(column_type, Real)
                cc[column_name]["type"] = "Float"
                cc[column_name]["julia_type"] = matching_subtype(column_type, Real)

                if !haskey(cc[column_name], "precision")
                    cc[column_name]["precision"] = precision
                end
            else
                cc[column_name]["type"] = "String"
            end
        end

        if !haskey(cc[column_name], "empty_value")
            if has_subtype(column_type, Nothing)
                cc[column_name]["empty_value"] = "<nothing>"
            elseif has_subtype(column_type, Missing)
                cc[column_name]["empty_value"] = "<missing>"
            else
                cc[column_name]["empty_value"] = ""
                cc[column_name]["required"] = true
            end
        end
    end

    parent = top_container()

    css = Dict(
        "height" => coalesce(height, "initial"),
        "max-height" => coalesce(max_height, "initial"),
    )
    set_css_to_achieve_layout(css, parent, false, fill_height)

    return create_dataframe(widgets, parent, id, data, cc, precision, decimal_separator, thousands_separator, onchange, args, css)
end

function create_file_uploader(
    widgets::Dict{String, Widget},
    parent::Dict,
    user_id::Any,
    label::String,
    types::Vector{String},
    multiple::Bool,
    max_file_size::Int,
    max_files::Int,
    onchange::Function,
    args::Vector,
    css::Dict
)::Union{Vector{UploadedFile}, UploadedFile, Nothing}

    # Input validation
    #---------------------
    if max_file_size <= 0
        throw(InvalidArgument(@named(max_file_size), "max_file_size must be a number greater than 0."))
    end

    if max_files <= 0
        throw(InvalidArgument(@named(max_files), "max_files must be a number greater than 0."))
    end

    # onchange validation
    if !function_accepts_arg_count(onchange, length(args))
        throw(InvalidArgument(@named(onchange), "`onchange` must accept the same number of arguments passed in `args` ($(length(args)))."))
    end

    for t in types
        if !is_valid_mime_or_extension(t)
            throw(InvalidArgument(@named(types), "Invalid file type: \"$(t)\". Each type in `types` must be a valid mimetype (e.g. \"image/png\", \"image/*\") or extension (e.g. \".png\")."))
        end
    end

    props = Dict(
        "type" => "file_uploader",
        "user_id" => user_id,
        "label" => label,
        "types" => types,
        "multiple" => multiple,
        "max_file_size" => max_file_size,
        "max_files" => max_files,
        "css" => css,
    )

    props["local_id"] = bytes2hex(sha256(JSON.json(props)))
    props["container_id"] = parent["id"]
    props["id"] = "$(props["container_id"])/$(props["local_id"])"

    widget = nothing

    if haskey(widgets, props["id"])
        widget = widgets[props["id"]]
        widget.alive = true
        props = widget.props
    else
        widget = Widget()
        widget.kind = WidgetKind_FileUploader
        widget.id = props["id"]
        widget.fragment_id = top_fragment().id
        widget.user_id = props["user_id"]
        widget.onchange = onchange
        widget.args = args
        widget.value = nothing
        widgets[props["id"]] = widget
        props["error"] = nothing
    end

    if !ismithing(widget.value)
        props["value"] = safe_serialization(widget.value)
    else
        props["value"] = nothing
    end
    widget.props = props

    push!(parent["children"], props)

    return widget.value
end

"""
# file_uploader

Creates a file input widget.

### Function Signature

```julia
function file_uploader(
    label           ::String;
    types           ::Vector{String}            =Vector{String}(),
    multiple        ::Bool                      =false,
    max_file_size   ::Union{Int, Nothing}       =nothing,
    max_files       ::Union{Int, Nothing}       =nothing,
    fill_width      ::Bool                      =false,
    show_label      ::Bool                      =true,
    id              ::Union{String, Nothing}    =nothing,
    onchange        ::Function                  =()->(),
    args            ::Vector                    =Vector(),
    css             ::Dict                      =Dict(),
)::Union{Vector{UploadedFile}, UploadedFile, Nothing}
```

 Argument     | Description
:------------------ |:-----------
 `label`        | A `String` to be displayed as the label for the file uploader. It can contain HTML.
 `types`        | A `Vector{String}` containing a list of acceptable file extensions and/or mimetypes. Example: `[".png", ".jpg", "application/pdf"]`. Tip: use `*` wildcard to accept all mimetypes begining with a prefix, e.g. `"image/*"`.
 `multiple`     | A `Bool` indicating wether to accept multiple files or not. Default `false`.
 `max_file_size`| An optional `Int` specifying the maximum file size accepted by the widget. If `nothing` (default), the limit set to the default value provided as argument of [`start_app()`](/docs/version/latest/api-reference/application-logic/start_app).
 `max_files`    | An optional `Int` specifying the maximum number of file accepted by the widget. If `nothing` (default), the limit set to the default value provided as argument of `start_app()`.
 `fill_width`   | A `Bool` indicating whether the widget should expand to fill the available horizontal space. Default: `false`.
 `show_label`   | A `Bool` indicating whether the label should be displayed. Default: `true`.
 `id`              | An optional identifier for the widget. If provided, it is used to uniquely identify the widget so you can reference it in other functions, like [`get_value()`](/docs/version/latest/api-reference/interface-elements/get_value) and [`set_value()`](/docs/version/latest/api-reference/interface-elements/get_value#setvalue).
 `onchange`        | A callback `Function`. This function is called when any cell value changes, before the app script is rerun.
 `args`            | A `Vector` of arguments that should be passed to the `onchange` callback function.
 `css`          | A `Dict` of additional CSS properties applied to the widget element.

### Return Value

If `multiple` is `false`, a single [`UploadedFile`](#uploadedfile) instance is returned if a
file was provided. If `multiple` is `true`, a `Vector{UploadedFile}` is returned
if any file was provided. If no file was provided, it returns `nothing`.

## UploadedFile

```julia
mutable struct UploadedFile
    id              ::String # unique id of the file generated by the app
    name            ::String # name of the file
    extension       ::String # file extension
    path            ::String # file path on the server side
    type            ::String # mimetype, e.g. "image/png"
    size            ::Int    # file size
    last_modified   ::Int    # last modification date timestamp
end
```

### Example

See [Image Filters Demo](https://magic.coisasdodavi.net/examples/image-filters) for a
`file_uploader()` example.
"""
function file_uploader(
    label           ::String;
    types           ::Vector{String}            =Vector{String}(),
    multiple        ::Bool                      =false,
    max_file_size   ::Union{Int, Nothing}       =nothing,
    max_files       ::Union{Int, Nothing}       =nothing,
    fill_width      ::Bool                      =false,
    show_label      ::Bool                      =true,
    id              ::Union{String, Nothing}    =nothing,
    onchange        ::Function                  =()->(),
    args            ::Vector                    =Vector(),
    css             ::Dict                      =Dict(),
)::Union{Vector{UploadedFile}, UploadedFile, Nothing}

    max_file_size = isnothing(max_file_size) ? g.upload_max_size : max_file_size
    max_files = !multiple ? 1 : max_files
    max_files = isnothing(max_files) ? g.upload_max_files : max_files

    task = ensure_app_task_exists()
    widgets = task.session.widgets
    parent = top_container()

    container_css = Dict()
    set_css_to_achieve_layout(container_css, parent, fill_width, false)

    if !isempty(label) && show_label
        col = column(gap="0.3em", css=container_css)
        col.html("label", label, css=Dict("font-size" => "0.9rem"))
        parent = col.container
    end

    set_css_to_achieve_layout(css, parent, fill_width, false)

    return create_file_uploader(widgets, parent, id, label, types, multiple, max_file_size, max_files, onchange, args, css)
end

"""
# make\\_uploaded\\_file

Creates an [`UploadedFile`](/docs/version/latest/api-reference/interface-elements/file_uploader#uploadedfile) from a local file, so it can be
handled with the same code that handles files provided via [`file_uploader()`](/docs/version/latest/api-reference/interface-elements/file_uploader).

### Function Signature

```julia
function make_uploaded_file(file_path::String)::UploadedFile
```

 Argument     | Description
:------------ |:-------------
 `file_path`  | A `String` with the path of an existing file.

### Return Value

An `UploadedFile` describing the file. Its `path` field holds the absolute path
of the file, and its `name`, `extension`, `type`, `size` and `last_modified`
fields are filled in from the file itself.
"""
function make_uploaded_file(file_path::String)::UploadedFile
    if !isfile(file_path) throw(InvalidArgument(@named(file_path), "`file_path` must be a valid existing file.")) end

    file_path = normalize_path(realpath(file_path))

    result = UploadedFile()
    result.id = "file_" * get_random_string(32-length("file_")-1)
    result.name = basename(file_path)
    result.extension = splitext(result.name)[2]
    result.path = file_path
    result.type = get_mime_type(file_path)
    info = stat(file_path)
    result.size = info.size
    result.last_modified = floor(Int, info.mtime)
    return result
end

function safe_serialization(uploaded_file::UploadedFile)::Dict
    # Returns a "serialization" of UploadedFile that is safe to be sent back
    # to the client.
    return Dict(
        "id" => uploaded_file.id,
        "name" => uploaded_file.name,
        "extension" => uploaded_file.extension,
        "type" => uploaded_file.type,
        "size" => uploaded_file.size,
        "last_modified" => uploaded_file.last_modified,
    )
end

function safe_serialization(uploaded_files::Union{Vector, Tuple})::Vector{Dict}
    result = Vector{Dict}()
    for uploaded_file in uploaded_files
        push!(result, safe_serialization(uploaded_file))
    end
    return result
end

# HTML
#----------------
function create_html(parent::Dict, tag::String, inner_html::String, attributes::Dict, css::Dict)::Nothing
    html = Dict(
        "type" => "html",
        "tag" => tag,
        "inner_html" => inner_html,
        "attributes" => attributes,
        "css" => css,
    )

    push!(parent["children"], html)
    return nothing
end

"""
# html

Render a raw HTML element.

### Function Signature

```julia
function html(
    tag         ::AbstractString,
    inner_html  ::AbstractString;
    attributes  ::Dict = Dict(),
    css         ::Dict = Dict()
)::Nothing
```

 Argument          | Description
:------------------ |:-----------
 `tag`             | A `String` specifying the HTML tag name to render (for example, `"div"`, `"span"`, or `"p"`).
 `inner_html`      | A `String` containing the raw HTML content to be placed inside the element.
 `attributes`      | A `Dict` of HTML attributes to apply to the element. Keys are attribute names and values are their corresponding values.
 `css`             | A `Dict` of CSS properties applied inline to the element.

### Return Value

Nothing.
"""
function html(
    tag::AbstractString,
    inner_html::AbstractString;
    attributes::Dict=Dict(),
    css::Dict=Dict()
)::Nothing
    return create_html(top_container(), String(tag), String(inner_html), attributes, css)
end

# Markdown rule for material icons, written as ":material/icon_name:", like in
# Streamlit. It produces the same element as `icon()`. Unknown icon names are
# kept as literal text, as are icons in code spans or escaped with a backslash.
struct MaterialIconRule end

const RE_MATERIAL_ICON = r"^:material/([a-z0-9_]+):"

function parse_material_icon(parser::CommonMark.InlineParser, block::CommonMark.Node)::Bool
    m = match(RE_MATERIAL_ICON, parser)

    if isnothing(m) || !haskey(MATERIAL_ICON_CODEPOINTS, m.captures[1])
        return false
    end

    CommonMark.consume(parser, m)
    node = CommonMark.Node(CommonMark.HtmlInline())
    node.literal = "<mg-icon mg-icon=\"material/$(m.captures[1])\"></mg-icon>"
    CommonMark.append_child(block, node)
    return true
end

CommonMark.inline_rule(::MaterialIconRule) = CommonMark.Rule(parse_material_icon, 1, ":")

function commonmark_parser()
    parser = CommonMark.Parser()
    CommonMark.enable!(parser, [AutoIdentifierRule(), TableRule(), FootnoteRule(), AttributeRule(), MaterialIconRule()])
    # Add other rules you need, e.g. CommonMark.AutolinkRule(), CommonMark.StrikethroughRule()
    return parser
end

# Parser for inline Markdown, such as the label of an expander. Block rules are
# disabled, so block syntax like "1. Introduction" or "# Title" is kept as
# literal text instead of becoming a list or a heading.
function commonmark_inline_parser()::CommonMark.Parser
    parser = CommonMark.Parser()
    CommonMark.disable!(parser, [AtxHeadingRule(), SetextHeadingRule(), ListItemRule(),
                                 BlockQuoteRule(), ThematicBreakRule(), FencedCodeBlockRule(),
                                 IndentedCodeBlockRule(), HtmlBlockRule()])
    CommonMark.enable!(parser, MaterialIconRule())
    return parser
end

function inline_markdown_to_html(text::AbstractString)::String
    # Collapse blank lines into a single line break. A blank line would start
    # a new paragraph, splitting the text and any raw HTML around it, e.g.
    # "<div>a\n\nb</div>" would become "<div>a</p>\n<p>b</div>".
    text = replace(text, r"(\r?\n[ \t]*){2,}" => "\n")

    result = strip(CommonMark.html(commonmark_inline_parser()(text)))

    # Remove the paragraph wrapper, so the result can be placed inline
    if startswith(result, "<p>") && endswith(result, "</p>")
        result = result[4:end-4]
    end

    return String(result)
end

"""
# markdown

Renders Markdown content as HTML.

The Markdown is parsed with [CommonMark.jl](https://github.com/MichaelHatherly/CommonMark.jl),
with support for tables and footnotes. Headings are automatically given an `id`
based on their text, so they can be linked to with a URL fragment. Material
icons can be inserted with `:material/icon_name:`, e.g. `:material/thumb_up:`.

### Function Signature

```julia
function markdown(
    markdown_text   ::AbstractString                ="";
    file            ::Union{AbstractString, Nothing}=nothing
)::Nothing

function markdown(md::Markdown.MD)::Nothing

function markdown(ast::CommonMark.Node)::Nothing
```

 Argument         | Description
:---------------- |:-----------
 `markdown_text`  | A `String` containing the Markdown to be rendered.
 `file`           | An optional `String` with the path of a UTF-8 Markdown file to be rendered. If provided, `markdown_text` is ignored.
 `md`             | A `Markdown.MD` object, such as the ones created with the `md"..."` string macro from Julia's `Markdown` standard library.
 `ast`            | A `CommonMark.Node` with an already parsed Markdown document.

### Return Value

Nothing.

### Example

```julia
markdown(\"""
## Title

Some **bold** text and a [link](https://github.com/nidoro/Magic.jl).

---
\""")

markdown(file="README.md")
```
"""
function markdown(ast::CommonMark.Node)::Nothing
    return html("div", CommonMark.html(ast), attributes=Dict("class" => "mg-markdown"))
end

function markdown(markdown_text::AbstractString=""; file::Union{AbstractString, Nothing}=nothing)::Nothing
    if !isnothing(file)
        markdown_text = assert_valid_utf8_file(@named(file))
    end
    ast = commonmark_parser()(markdown_text)
    return markdown(ast)
end

function markdown(md::Markdown.MD)::Nothing
    return markdown(Markdown.plain(md))
end

"""
# link

Display a link styled as a button.

### Function Signature

```julia
function link(
    label           ::String,
    url             ::String;
    style           ::String                    ="secondary",
    new_tab         ::Bool                      =false,
    icon            ::String                    ="",
    fill_width      ::Bool                      =false,
    font_weight     ::Union{String, Nothing}    =nothing,
    padding         ::Union{String, Nothing}    =nothing,
    justify_content ::Union{String, Nothing}    =nothing,
    background      ::Union{String, Nothing}    =nothing,
    hover_background::Union{String, Nothing}    =nothing,
    css             ::Dict                      =Dict()
)::Nothing
```

 Argument        | Description
:------------------ |:-----------
 `label`        | A `String` to be displayed as the link text. It can contain HTML.
 `url`          | A `String` specifying the destination URL of the link.
 `style`        | A `String` defining the visual style of the link. Accepted values: `"primary"`, `"secondary"`, or `"naked"`. Default: `"secondary"`.
 `new_tab`      | A `Bool` indicating whether the link should open in a new browser tab. Default: `false`.
 `icon`    | A `String` in the format `material/icon_name`, displayed after the label. Example: `material/thumb_up`. If empty and `new_tab` is `true`, the `material/open_in_new` icon is used.<br/><br/>Check out [Material Icons](https://fonts.google.com/icons?icon.set=Material+Icons) to learn the icon names.
 `fill_width` | A `Bool` indicating whether the link should expand to fill the available horizontal space. Default: `false`.
 `font_weight` | An optional `String` specifying the font weight of the link label. Corresponds to the CSS `font-weight` property. Example values: `"normal"`, `"bold"`, `"600"`.
 `padding` | An optional `String` specifying the inner spacing of the link. Corresponds to the CSS `padding` property. Example: `"0.5rem 1rem"`.
 `justify_content` | An optional `String` controlling the horizontal alignment of the link content. Corresponds to the CSS `justify-content` property. Example values: `flex-start`, `center`, `space-between`.
 `background` | An optional `String` specifying the background color of the link using a CSS color value. Overrides the color defined by `style`.
 `hover_background` | An optional `String` specifying the background color of the link when the mouse hovers over it, using a CSS color value. Overrides the color defined by `style`.
 `css`          | A `Dict` of CSS properties applied inline to the element.

### Return Value

Nothing.
"""
function link(
    label           ::String,
    url             ::String;
    style           ::String                    ="secondary",
    new_tab         ::Bool                      =false,
    icon            ::String                    ="",
    fill_width      ::Bool                      =false,
    font_weight     ::Union{String, Nothing}    =nothing,
    padding         ::Union{String, Nothing}    =nothing,
    justify_content ::Union{String, Nothing}    =nothing,
    background      ::Union{String, Nothing}    =nothing,
    hover_background::Union{String, Nothing}    =nothing,
    highlight       ::Bool                      =false,
    css             ::Dict                      =Dict()
)::Nothing

    # Input validation
    #---------------------
    assert_string_in_list(@named(style), ("primary", "secondary", "naked"))

    if icon == "" && new_tab
        icon = "material/open_in_new"
    end

    icon_html = ""
    if !isempty(icon)
        assert_valid_material_icon(@named(icon))
        icon_html = "<mg-icon mg-icon='$icon'></mg-icon>"
    end


    if !isnothing(font_weight)
        set_css_if_not_set(css, "font-weight", font_weight)
    end

    if highlight
        set_css_if_not_set(css, "--button-bg", "var(--mg-button-highlight-background)")
    elseif !isnothing(background)
        set_css_if_not_set(css, "--button-bg", background)
    end

    if !isnothing(padding)
        set_css_if_not_set(css, "padding", padding)
    end

    if !isnothing(justify_content)
        set_css_if_not_set(css, "justify-content", justify_content)
    end

    if !isnothing(hover_background)
        set_css_if_not_set(css, "--button-hover-bg", hover_background)
    end

    combined_css = Dict("white-space" => "nowrap")
    set_css_to_achieve_layout(css, top_container(), fill_width, false)
    merge!(combined_css, css)

    html(
        "a",
        "$label$icon_html",
        css=combined_css,
        attributes=Dict(
            "class" => "mg-link dd-button mg-button-style-$(style)",
            "href" => url,
            "target" => new_tab ? "_blank" : ""
        )
    )
    return nothing
end

"""
# space

Inserts an empty space in the page.

### Function Signature

```julia
function space(; width::String="1px", height::String="1px")::Nothing
```

 Argument               | Description
:---------------------- |:-----------
 `width`    | A `String` specifying the width of the empty space using CSS units like `px` or `rem`.
 `height`    | A `String` specifying the height of the empty space using CSS units like `px` or `rem`.

### Return Value

Nothing.
"""
space(; width::String="1px", height::String="1px") = html("div", "", css=Dict("width" => width, "height" => height, "min-width" => width, "min-height" => height))

# Text, headers and icons
#-----------------------------
function maybe_prepend_icon(text::AbstractString, icon::AbstractString, icon_color::AbstractString)::String
    if length(icon) > 0
        assert_valid_material_icon(@named(icon))

        style = ""
        if length(icon_color) > 0
            style = "color: $icon_color"
        end
        result = "<mg-icon mg-icon='$icon' style='$(style)'></mg-icon> $text"
        return result
    end
    return text
end

function slugify(s::AbstractString)
    # Generated by Claude
    s = Unicode.normalize(s, :NFKD)          # split accents from base letters
    s = replace(s, r"\p{Mn}" => "")          # drop combining marks (é -> e)
    s = lowercase(s)
    s = replace(s, r"[^a-z0-9\s-]" => "")    # drop punctuation and symbols
    s = replace(s, r"[\s-]+" => "-")         # collapse spaces/hyphens into one hyphen
    return strip(s, '-')                     # no leading/trailing hyphens
end

"""
# headers

Family of functions `h1`, `h2`, `h3`, `h4`, `h5` and `h6` to display the 6 different levels of heading.

### Function Signature

```julia
# same signature for h1, h2, h3, h4, h5 and h6

function h1(
    text             ::String;
    icon             ::String = "",
    icon_color       ::String = "",
    show_anchor_link ::Bool   = true,
    css              ::Dict   = Dict()
)::Nothing
```

 Argument        | Description
:------------------ |:-----------
 `text`         | A `String` containing the heading text. It can contain HTML.
 `icon`    | A `String` in the format `material/icon_name`. Example: `material/thumb_up`.<br/><br/>Check out [Material Icons](https://fonts.google.com/icons?icon.set=Material+Icons) to learn the icon names.
 `icon_color`   | An optional `String` specifying the color of the icon using a CSS color value.
 `show_anchor_link` | A `Bool`. If `true`, the heading gets an `id` attribute derived from its text, so it can be linked to directly with a URL fragment (for example, `#my-heading`), and a link icon is shown next to it that copies this URL to the clipboard when clicked. Default: `true`.
 `css`          | A `Dict` of additional CSS properties applied to the heading element.

### Return Value

Nothing.
"""
function header(tag::AbstractString, text::AbstractString, icon::AbstractString, icon_color::AbstractString, show_anchor_link::Bool, css::Dict)::Nothing
    attributes = Dict()
    if show_anchor_link
        attributes["id"] = slugify(text)
    end
    return html(tag, maybe_prepend_icon(text, icon, icon_color), attributes=attributes, css=css)
end

@doc @doc(header) h1
h1(text::String; icon::String="", icon_color::String="", show_anchor_link::Bool=true, css::Dict=Dict()) = header("h1", text, icon, icon_color, show_anchor_link, css)

@doc @doc(header) h2
h2(text::String; icon::String="", icon_color::String="", show_anchor_link::Bool=true, css::Dict=Dict()) = header("h2", text, icon, icon_color, show_anchor_link, css)

@doc @doc(header) h3
h3(text::String; icon::String="", icon_color::String="", show_anchor_link::Bool=true, css::Dict=Dict()) = header("h3", text, icon, icon_color, show_anchor_link, css)

@doc @doc(header) h4
h4(text::String; icon::String="", icon_color::String="", show_anchor_link::Bool=true, css::Dict=Dict()) = header("h4", text, icon, icon_color, show_anchor_link, css)

@doc @doc(header) h5
h5(text::String; icon::String="", icon_color::String="", show_anchor_link::Bool=true, css::Dict=Dict()) = header("h5", text, icon, icon_color, show_anchor_link, css)

@doc @doc(header) h6
h6(text::String; icon::String="", icon_color::String="", show_anchor_link::Bool=true, css::Dict=Dict()) = header("h6", text, icon, icon_color, show_anchor_link, css)

"""
# icon

Display an icon.

### Function Signature

```julia
function icon(
    icon   ::String;
    color  ::String = "inherit",
    size   ::String = "inherit",
    weight ::String = "inherit"
)::Nothing
```

 Argument    | Description
:------------------ |:-----------
 `icon`    | A `String` in the format `material/icon_name`. Example: `material/thumb_up`.<br/><br/>Check out [Material Icons](https://fonts.google.com/icons?icon.set=Material+Icons) to learn the icon names.
 `color`    | A `String` specifying the icon color using a CSS value. Default: `"inherit"`.
 `size`     | A `String` specifying the icon size using a CSS value. Default: `"inherit"`.
 `weight`   | A `String` specifying the icon weight or thickness, depending on the icon set. Default: `"inherit"`.

### Return Value

Nothing.
"""
function icon(icon::String; color::String="inherit", size::String="inherit", weight::String="inherit")::Nothing
    assert_valid_material_icon(@named(icon))
    html("mg-icon", "", attributes=Dict("mg-icon" => icon), css=Dict("color" => color, "font-size" => size, "font-weight" => weight))
    return nothing
end

"""
# text

Display a text.

### Function Signature

```julia
function text(anything::Any)::Nothing
```

 Argument    | Description
:------------------ |:-----------
 `text`     | The content to be displayed. If the value is a `AbstractString`, it is rendered as-is. Otherwise, its string representation is obtained using `repr()`.

### Return Value

Nothing.
"""
text(anything::Any) = html("p", anything isa AbstractString ? anything : repr(anything))

# Code
#------------
function create_code(widgets::Dict{String, Widget}, parent::Dict, initial_value::String, show_line_numbers::Bool, css::Dict)::String
    props = Dict(
        "type" => "code",
        "initial_value" => initial_value,
        "show_line_numbers" => show_line_numbers,
        "css" => css,
    )

    props["local_id"] = bytes2hex(sha256(JSON.json(props)))
    props["container_id"] = parent["id"]
    props["id"] = "$(props["container_id"])/$(props["local_id"])"

    push!(parent["children"], props)

    widget = nothing

    if haskey(widgets, props["id"])
        widget = widgets[props["id"]]
        widget.alive = true
    else
        widget = Widget()
        widget.kind = WidgetKind_Code
        widget.id = props["id"]
        widget.fragment_id = top_fragment().id
        widget.value = initial_value
        widgets[props["id"]] = widget
    end

    widget.props = props

    return widget.value
end

"""
# code

Display a read-only code block.

### Function Signature

```julia
function code(
    initial_value       ::String                  ="";
    initial_value_file  ::Union{String, Nothing}  =nothing,
    fill_width          ::Bool                    =true,
    max_width           ::String                  ="100%",
    max_height          ::String                  ="initial",
    padding             ::String                  ="0",
    strip_whitespace    ::Bool                    =true,
    show_line_numbers   ::Bool                    =false,
    css                 ::Dict                    =Dict("overflow-y" => "auto")
)::String
```

 Argument               | Description
:---------------------- |:-----------
 `initial_value`        | A `String` containing the initial code content to display.
 `initial_value_file`   | An optional path to a file whose contents will be loaded as the initial code value. If provided, it takes precedence over `initial_value`.
 `fill_width`           | A `Bool` indicating whether the code block should expand to fill the available horizontal space. Default: `true`.
 `max_width`            | A `String` specifying the maximum width of the code block using a CSS value (for example, `"100%"` or `"800px"`).
 `max_height`           | A `String` specifying the maximum height of the code block using a CSS value. If the content exceeds this height, it becomes scrollable.
 `padding`              | A `String` specifying the padding applied inside the code block using a CSS value.
 `strip_whitespace`     | A `Bool` indicating whether leading and trailing whitespace should be removed from the initial code content. Default: `true`.
 `show_line_numbers`    | A `Bool` indicating whether line numbers should be shown or not. Default: `false`.
 `css`                  | A `Dict` of additional CSS properties applied to the code block.

### Return Value

A `String` containing the current code content.
"""
function code(
    initial_value       ::String                  ="";
    initial_value_file  ::Union{String, Nothing}  =nothing,
    fill_width          ::Bool                    =true,
    max_width           ::String                  ="100%",
    max_height          ::String                  ="initial",
    padding             ::String                  ="0",
    strip_whitespace    ::Bool                    =true,
    show_line_numbers   ::Bool                    =false,
    css                 ::Dict                    =Dict("overflow-y" => "auto")
)::String

    task = ensure_app_task_exists()
    widgets = task.session.widgets

    if !isnothing(initial_value_file)
        initial_value = assert_valid_utf8_file(@named(initial_value_file))
    end

    if !haskey(css, "flex-grow") && !haskey(css, "width")
        set_css_to_achieve_layout(css, top_container(), fill_width, false)
    end

    set_css_if_not_set(css, "padding", padding)
    set_css_if_not_set(css, "max-width", max_width)
    set_css_if_not_set(css, "max-height", max_height)

    if strip_whitespace
        initial_value = String(strip(initial_value))
    end

    return create_code(widgets, top_container(), initial_value, show_line_numbers, css)
end

# Metric
#-------------
function create_metric(
    label::String,
    value_html::String,
    delta_html::Union{String, Nothing},
    delta_color::Union{String, Nothing},
    delta_background::Union{String, Nothing}
)::Nothing

    @push column(gap="0")
        html("label", label, css=Dict("font-size" => "0.85rem"))
        html("span", value_html, css=Dict("font-size" => "1.8rem"))
        if !isnothing(delta_html)
            html(
                "span",
                delta_html,
                css=Dict(
                    "font-size" => "0.85rem",
                    "color" => delta_color,
                    "background" => delta_background,
                    "border-radius" => "100vw",
                    "padding" => ".2em .4em",
                    "display" => "flex",
                    "align-items" => "center"
                )
            )
        end
    @pop

    return nothing
end

"""
# metric

Display a metric value with an optional delta indicator.

### Function Signature

```julia
function metric(
    label               ::String,
    value               ::Real,
    unit                ::String                    ="";
    delta               ::Union{Real, Nothing}      =nothing,
    delta_unit          ::Union{String, Nothing}    =nothing,
    higher_is_better    ::Bool                      =true,
    precision           ::Union{Int, Nothing}       =nothing,
    delta_precision     ::Union{Int, Nothing}       =nothing,
    decimal_separator   ::String                    =".",
    thousands_separator ::String                    =""
)::Nothing
```

 Argument               | Description
:---------------------- |:-----------
 `label`               | A `String` used as the label for the metric.
 `value`               | A `Real` representing the main value of the metric.
 `unit`               | An optional `String` representing the measurement unit of `value`. Examples: `ºC`, `m/s`.
 `delta`               | An optional `String` representing the change of the metric value.
 `delta_unit`               | An optional `String` representing the measurement unit of `delta`. If `nothing` (default), the same value of `unit` is used.
 `higher_is_better`    | A `Bool` indicating whether an increase in the metric value should be considered positive. Default: `true`.
 `precision`           | An optional `Integer` indicating with how many decimal places `value` should be displayed.
 `delta_precision`     | An optional `Integer` indicating with how many decimal places `delta` should be displayed. If `nothing` (default), the same value of `precision` is used.
 `decimal_separator`       | A `String` specifying the character that should be used as decimal separator. Default: `"."`.
 `thousands_separator`       | A `String` specifying the character that should be used as thousands separator. Default: `""`.

### Return Value

Nothing.

### Examples

See [Seattle Weather](https://magic.coisasdodavi.net/examples/seattle-weather).
"""
function metric(
    label               ::String,
    value               ::Real,
    unit                ::String                    ="";
    delta               ::Union{Real, Nothing}      =nothing,
    delta_unit          ::Union{String, Nothing}    =nothing,
    higher_is_better    ::Bool                      =true,
    precision           ::Union{Int, Nothing}       =nothing,
    delta_precision     ::Union{Int, Nothing}       =nothing,
    decimal_separator   ::String                    =".",
    thousands_separator ::String                    =""
)::Nothing

    if isnothing(delta_unit)
        delta_unit = unit
    end

    if isnothing(delta_precision)
        delta_precision = precision
    end

    delta_html = nothing
    color, background = "#555555", "#dddddd"

    if !isnothing(delta)
        if higher_is_better
            if delta > 0
                color, background = "#0b8a07", "#a6f9a6"
            elseif delta < 0
                color, background = "#bf0b0b", "#fbacac"
            end
        else
            if delta > 0
                color, background = "#bf0b0b", "#fbacac"
            elseif delta < 0
                color, background = "#0b8a07", "#a6f9a6"
            end
        end

        icon = "material/trending_flat"

        if delta > 0
            icon = "material/arrow_upward"
        elseif delta < 0
            icon = "material/arrow_downward"
        end

        icon_html = "<mg-icon mg-icon='$icon' style='font-size: 1.1em; color: $color; background: $background'></mg-icon>"
        delta_html = icon_html * " " * stringify(delta, precision=delta_precision, decimal_separator=decimal_separator, thousands_separator=thousands_separator) * delta_unit
    end

    value_html = stringify(value, precision=precision, decimal_separator=decimal_separator, thousands_separator=thousands_separator) * unit

    return create_metric(label, value_html, delta_html, color, background)
end

metric(label::String, value::String)::Nothing = create_metric(label, value, nothing, nothing, nothing)

# Misc
#---------
maybe_get_default_value = (user_id::Union{String, Nothing}) -> (user_id != nothing ? get_default_value(user_id) : nothing)

function get_widget_by_user_id(widgets::Dict{String, Widget}, user_id::String)::Union{Widget, Missing}
    for widget in values(widgets)
        if widget.user_id == user_id
            return widget
        end
    end
    return missing
end

function get_widget_by_label(client_id::Cint, label::String)::Union{Widget, Missing}
    session = get_session(client_id)

    for widget in values(session.widgets)
        props = widget.props
        if haskey(props, "label") && props["label"] == label
            return widget
        end
    end

    return missing
end

DOC_WIDGET_VALUE = """
# Widget Value

You can get and set the value of uniquely identified widgets via the
[`get_value()`](#getvalue) and [`set_value()`](#setvalue) functions.

All widget creation functions accept a user-defined `id` as an argument.
A widget is uniquely identified if, at the moment of its creation, a user
defined `id` was provided. Example:

```julia
selectbox("Selectbox", initial_value="C", options=["A", "B", "C"], id="my_selectbox")
set_value("my_selectbox", "B")
value = get_value("my_selectbox") # value = "B"
```

`get_value()` can be called even before the creation of a widget, in which case
it will return either `missing` or, if the widget has a default value previously
set with [`set_default_value()`](#setdefaultvalue), its default value. So, as you might have
guessed, `set_default_value()` can also be called before the creation of a
widget. Example:

```julia
set_default_value("my_selectbox", "B")
value = get_value("my_selectbox") # value = "B"
selectbox("Selectbox", options=["A", "B", "C"], id="my_selectbox")
```

The rationale behind this API behaviour is that, by setting a default value
before the creation of a widget, you can guarantee that `get_value()` will
always return the value of the widget, regardless if it has been already
created or not: if it has been created, it returns its actual value, and if it
hasn't been created yet, it returns the value it will be assigned when it is
created.

## `get_value()`

Retrieves the value of a uniquely identified widget.

### Function Signature

```julia
function get_value(id::String)::Any
```

 Argument  | Description
:---------- |:-------------
 `id` | User-defined widget id.

### Return Value

If a widget with the passed id already exists, it returns the value of the
widget.

If it doesn't exists yet but a default value has been assigned to it via
a previous call to `set_default_value()`, it returns the default value.

Otherwise, it returns `missing`.

## `set_value()`

Sets the value of a uniquely identified widget.

### Function Signature

```julia
function set_value(id::String, value::Any)::Any
```

 Argument  | Description
:---------- |:-------------
 `id` | User-defined widget id.
 `value` | The value that should be assigned to the widget. Its type must be compatible with the widget's kind.

## `get_default_value()`

Retrieves the default value of a uniquely identified widget. A widget has a
default value if, and only if, it has been assigned one via a
`set_default_value()` call.

### Function Signature

```julia
function get_default_value(id::String)::Any
```

 Argument  | Description
:---------- |:-------------
 `id` | User-defined widget id.

### Return Value

Returns the default value assigned to the widget associated with the `id` via
a previous call to `set_default_value()`.

## `set_default_value()`

Sets the default value of a uniquely identified widget.

### Function Signature

```julia
function set_default_value(id::String, value::Any)::Nothing
```

 Argument  | Description
:---------- |:-------------
 `id` | User-defined widget id.
 `value` | The default value that should be assigned to the widget. Its type must be compatible with the widget's kind.
"""

@doc DOC_WIDGET_VALUE set_default_value
function set_default_value(user_id::String, value::Any)::Nothing
    task = ensure_app_task_exists()
    task.session.widget_defaults[user_id] = value
    widget = get_widget_by_user_id(task.session.widgets, user_id)
    if widget !== missing
        widget.props["default_value"] = value
    end
    return nothing
end

function get_widget_default_value(session::Session, user_id::String)::Any
    if haskey(session.widget_defaults, user_id)
        return session.widget_defaults[user_id]
    end
    return missing
end

@doc DOC_WIDGET_VALUE get_default_value
function get_default_value(user_id::String)::Any
    task = ensure_app_task_exists()
    return get_widget_default_value(task.session, user_id)
end

@doc DOC_WIDGET_VALUE set_value
function set_value(user_id::String, value::Any)::Any
    task = ensure_app_task_exists()
    widget = get_widget_by_user_id(task.session.widgets, user_id)
    if !ismithing(widget)
        if widget.kind == WidgetKind_Selectbox
            if !isnothing(value)
                if !widget.props["multiple"]
                    if value isa Union{String, Number}
                        if value in widget.props["options"]
                            widget.value = value
                        else
                            throw(InvalidArgument(@named(value), "You tried to assign to a selectbox a value that is not one of the options of the selecbox."))
                        end
                    else
                        throw(InvalidArgument(@named(value), "You tried to assign to a selectbox a value is not a String or Number."))
                    end
                else
                    if value isa Union{Vector, Tuple}
                        for v in value
                            if !(v in widget.props["options"])
                                throw(InvalidArgument(@named(value), "You tried to assign to a multiselect selectbox one or more values that are not one of the options of the selecbox: `$(v)`."))
                            end
                        end
                        widget.value = value
                    else
                        throw(InvalidArgument(@named(value), "You tried to assign to a multiselect selectbox a value is not a Vector or Tuple."))
                    end
                end
            else
                widget.value = value
            end
        elseif widget.kind == WidgetKind_Checkboxes
            if !isnothing(value)
                if !widget.props["multiple"]
                    if value isa Bool
                        widget.value = value
                    else
                        throw(InvalidArgument(@named(value), "You tried to assign to a checkbox a value is not a Bool."))
                    end
                else
                    if value isa Union{Vector, Tuple}
                        for v in value
                            if !(v in widget.props["options"])
                                throw(InvalidArgument(@named(value), "You tried to assign to a checkboxes one or more values that are not one of the options of the checkboxes: `$(v)`."))
                            end
                        end
                        widget.value = value
                    else
                        throw(InvalidArgument(@named(value), "You tried to assign to a checkboxes a value is not a Vector or Tuple."))
                    end
                end
            else
                if !widget.props["multiple"]
                    widget.value = false
                else
                    widget.value = []
                end
            end
        elseif widget.kind == WidgetKind_Radio
            if !isnothing(value)
                if value isa Union{String, Number}
                    if value in widget.props["options"]
                        widget.value = value
                    else
                        throw(InvalidArgument(@named(value), "You tried to assign to a radio a value is not one of its possible value options."))
                    end
                else
                    throw(InvalidArgument(@named(value), "You tried to assign to a radio a value is not a String or Number."))
                end
            elseif widget.props["allow_nothing"]
                widget.value = nothing
            else
                widget.value = widget.props["options"][1]
            end
        elseif widget.kind == WidgetKind_CycleButton
            if !isnothing(value)
                if value isa AbstractString
                    if value in widget.props["options"]
                        widget.value = value
                    else
                        throw(InvalidArgument(@named(value), "You tried to assign to a cycle_button a value that is not one of its options."))
                    end
                else
                    throw(InvalidArgument(@named(value), "You tried to assign to a cycle_button a value that is not a String."))
                end
            else
                widget.value = widget.props["options"][1]
            end
        elseif widget.kind == WidgetKind_TextInput
            if !isnothing(value)
                if value isa AbstractString
                    widget.value = value
                else
                    throw(InvalidArgument(@named(value), "You tried to assign to a text_input a value is not an AbstractString."))
                end
            else
                widget.value = nothing
            end
        elseif widget.kind == WidgetKind_NumberInput
            if !isnothing(value)
                if value isa Real
                    widget.value = convert(widget.props["num_type"], value)
                    if !ismithing(widget.props["min"]) widget.value = convert(widget.props["num_type"], max(widget.value, widget.props["min"])) end
                    if !ismithing(widget.props["max"]) widget.value = convert(widget.props["num_type"], min(widget.value, widget.props["max"])) end
                else
                    throw(InvalidArgument(@named(value), "You tried to assign to a number_input a value is not an Real."))
                end
            else
                widget.value = nothing
            end
        elseif widget.kind == WidgetKind_Slider
            if !isnothing(value)
                if value isa Real
                    widget.value = convert(widget.props["num_type"], clamp(value, widget.props["min"], widget.props["max"]))
                else
                    throw(InvalidArgument(@named(value), "You tried to assign to a slider a value is not an Real."))
                end
            else
                widget.value = widget.props["min"]
            end
        elseif widget.kind == WidgetKind_FileUploader
            if !isnothing(value)
                if !widget.props["multiple"]
                    if value isa UploadedFile
                        # TODO: check if the value is valid, i.e., validate the value of each struct field.
                        widget.value = value
                    else
                        throw(InvalidArgument(@named(value), "You tried to assign to a file_uploader a value is not an UploadedFile."))
                    end
                else
                    if value isa Union{Vector, Tuple}
                        for up in value
                            if up isa UploadedFile
                                # TODO: check if the value is valid, i.e., validate the value of each struct field.
                                widget.value = value
                            else
                                throw(InvalidArgument(@named(value), "You tried to assign to a file_uploader a value is not an UploadedFile."))
                            end
                        end
                    else
                        throw(InvalidArgument(@named(value), "You tried to assign to a multi-file file_uploader a value is not a Vector or Tuple."))
                    end
                end
            else
                widget.value = nothing
            end

            widget.props["error"] = nothing
        elseif widget.kind == WidgetKind_ColorPicker
            if !isnothing(value)
                if value isa String
                    normalized = normalize_html_color(value)
                    if isnothing(normalized)
                        throw(InvalidArgument(@named(value), "Not a valid hexadecimal color."))
                    end
                    widget.value = normalized
                else
                    throw(InvalidArgument(@named(value), "You tried to assign to a color_picker a value that is not a String."))
                end
            else
                widget.value = coalesce(widget.props["default_value"], "#000000")
            end
        else
            widget.value = value
        end
    else
        throw(InvalidArgument(@named(user_id), "No widget with this id was found: \"$(user_id)\"."))
    end

    if widget.value isa UploadedFile
        # NOTE: The reason why we don't assign widget.value to props["value"]
        # when value is an UploadedFile is not because of serialization, because
        # JSON can serialize structs just fine, but because UploadedFile holds
        # server-side information, like path. From a security stand-point,
        # giving away such information is not good, even though it is not
        # automatically critially bad.
        widget.props["value"] = safe_serialization(widget.value)
    else
        widget.props["value"] = widget.value
    end

    return widget.value
end

function get_widget_value(session::Session, user_id::String)::Any
    widget = get_widget_by_user_id(session.widgets, user_id)
    if widget === missing
        return get_widget_default_value(session, user_id)
    elseif widget.value === nothing
        def_value = get_widget_default_value(session, user_id)
        if def_value !== missing
            return def_value
        else
            return nothing
        end
    end
    return widget.value
end

@doc DOC_WIDGET_VALUE get_value
function get_value(user_id::String)::Any
    task = ensure_app_task_exists()
    return get_widget_value(task.session, user_id)
end

function get_widget_value(client_id::Cint, user_id::String)::Any
    session = get_session(client_id)
    return get_widget_value(session, user_id)
end

"""
# get\\_changes

Retrieves the cell edits made by the user on a uniquely identified [`dataframe()`](/docs/version/latest/api-reference/interface-elements/dataframe)
widget.

### Function Signature

```julia
function get_changes(id::String)::Union{Dict{Int, Dict{String, Any}}, Missing}
```

 Argument  | Description
:---------- |:-------------
 `id` | User-defined widget id, as passed to `dataframe()`.

### Return Value

If no widget with the passed id exists, returns `missing`.

Otherwise, returns a `Dict` mapping each edited row index in the current rerun
to a `Dict` that maps each edited column name in that row to its new value.

### Example

```julia
function change_callback()
    changes = get_changes("my_df")
    for (row, cols) in changes
        for (col, value) in cols
            println("Row \$row, column \$col: \$value")
        end
    end
end

dataframe(df, editable=true, id="my_df", onchange=change_callback)
```
"""
function get_changes(user_id::String)::Union{Missing, Dict{Int, Dict{String, Any}}}
    task = ensure_app_task_exists()
    widget = get_widget_by_user_id(task.session.widgets, user_id)
    if widget === missing
        return missing
    end
    return widget.changes
end

"""
# spinner

Displays an animated loading spinner.

### Function Signature

```julia
function spinner(size::String="medium")::Nothing
```

 Argument  | Description
:---------- |:-------------
 `size`    | A `String` specifying the size of the spinner. Possible values: `"small"`, `"medium"` (default), `"large"`, or any CSS length value (for example, `"40px"`).

### Return Value

Nothing.
"""
function spinner(size::String="medium")::Nothing
    if      size == "small"     size = "25px"
    elseif  size == "medium"    size = "50px"
    elseif  size == "large"     size = "75px"
    end

    column(align_items="center", css=Dict("width" => "calc(var(--spinner-size) * 10)", "--spinner-size" => "calc($(size) / 2.5)")) do
        html("dd-spinner", "")
    end

    return nothing
end

"""
# progress\\_bar

Displays a progress bar.

### Function Signatures

```julia
function progress_bar(
    progress    ::Real;
    message     ::Union{AbstractString, Nothing}=nothing,
    show_label  ::Bool                          =true,
    max_width   ::String                        ="100%"
)::Nothing

function progress_bar(
    progress    ::ProgressSnapshot;
    show_label  ::Bool      =true,
    max_width   ::String    ="100%"
)::Nothing

function progress_bar(
    job_id      ::String;
    show_label  ::Bool      =true,
    max_width   ::String    ="100%"
)::Nothing
```

 Argument      | Description
:------------- |:-------------
 `progress`    | Either a `Real` between `0` and `1` specifying the progress to be displayed, or a `ProgressSnapshot`, as returned by [`get_progress_snapshot()`](/docs/version/latest/api-reference/jobs/get_progress), whose progress and message are displayed.
 `job_id`      | A `String` with the id of a job created with [`@job`](/docs/version/latest/api-reference/jobs/@job). The current progress of the job is displayed. If the job does not exist, an empty progress bar is displayed.
 `message`     | An optional `String` displayed above the bar. If `nothing` (default), the progress percentage is displayed (for example, `"42%"`).
 `show_label`  | A `Bool` indicating whether the message should be displayed above the bar. Default: `true`.
 `max_width`   | A `String` specifying the maximum width of the progress bar using a CSS value. Default: `"100%"`.

### Return Value

Nothing.

### Examples

```julia
progress_bar(0.42)
progress_bar(0.75, message="Loading data...")
```
"""
function progress_bar(
    progress    ::Real;
    message     ::Union{AbstractString, Nothing}=nothing,
    show_label  ::Bool=true,
    max_width   ::String="100%"
)::Nothing

    if isnothing(message)
        message = "$(ceil(Int, progress*100))%"
    end

    column(fill_width=true, max_width=max_width, gap="0px") do
        if show_label
            text(message)
        end
        column(fill_width=true, css=Dict("position" => "relative", "height" => "13px")) do
            html("div", """
                <div class="left-bar"></div>
            """, attributes=Dict("class" => "mg-progress-bar"), css=Dict("--progress" => "$(Float64(progress) * 100)%"))
        end
    end
    return nothing
end

function progress_bar(progress::ProgressSnapshot; show_label::Bool=true, max_width::String="100%")::Nothing
    return progress_bar(progress.progress, message=progress.message, show_label=show_label, max_width=max_width)
end

function progress_bar(job_id::String; show_label::Bool=true, max_width::String="100%")::Nothing
    if job_exists(job_id)
        progress = get_progress_snapshot(job_id)
        return progress_bar(progress, show_label=show_label, max_width=max_width)
    else
        return progress_bar(0, message="&nbsp;", show_label=show_label, max_width=max_width)
    end
end

"""
# x\\_button

Special button to be used within a [`dialog()`](/docs/version/latest/api-reference/layout-elements/dialog). Displays a close button
(an "X" icon) in the top-right of the dialog.
When clicked, the entire app is rerun, which closes the dialog unless the app
calls `dialog()` again.

### Function Signature

```julia
function x_button()::Bool
```

### Return Value

`true` if the button was clicked, `false` otherwise.

### Example

```julia
if button("Open Dialog")
    dialog() do
        x_button()
        h2("Dialog")
        text("Click the X to close this dialog.")
    end
end
```
"""
function x_button()::Bool
    result = button("", style="close_dialog")
    if result
        rerun()
    end
    return result
end

function progress_dialog(
    job::Union{AsyncJob, AbstractString};
    fragment_id::String="magic_spinner",
    title::Union{String, Nothing}=nothing
)::Fragment

    assert_string_in_list(@named(fragment_id), ["magic_spinner", "magic_progress_bar"])

    if job isa AbstractString
        job = get_job(job)
    end

    if isnothing(title)
        title = "Please wait"
    end

    frag = dialog(fragment_id) do
        if x_button()
            if is_running(job)
                stop(job)
            end
        end

        if !is_errored(job)
            h2(title)

            column(fill_width=true, align_items="center") do
                progress = get_progress_snapshot(job)

                if fragment_id == "magic_spinner"
                    space(height="1em")
                    spinner()
                    space(height="1em")
                    text(progress.message)
                elseif fragment_id == "magic_progress_bar"
                    space(height="0.5em")
                    progress_bar(progress.progress)
                    space(height="1em")
                end
            end

            if is_done(job)
                rerun()
            end
        else
            h2("Error")

            column(fill_width=true, align_items="center") do
                progress = get_last_progress_snapshot(job)

                if fragment_id == "magic_spinner"
                    space(height="0.5em")
                    #spinner()
                    #space(height="1em")
                    text(progress.message)
                elseif fragment_id == "magic_progress_bar"
                    space(height="0.5em")
                    progress_bar(progress.progress)
                end
            end

            display_rerun_error(job.caught_error, max_height="300px")
        end
    end

    job.fragments = String[]
    bind_fragment(job, frag)
    return frag
end

