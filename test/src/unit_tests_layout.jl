@testset "set_page_layout(...) input validation and initialization" begin
    @maybe_suppress @info """
    ------------------------------------------------------------------
    Test: set_page_layout(...) input validation and initialization
    ------------------------------------------------------------------------
    """

    @test_throws Magic.IncorrectUsage set_page_layout("wide")

    # Tests that don't throw exceptions
    #--------------------------------------
    tests = [
    ]

    @maybe_suppress begin
        for test in tests
            @test start_app(test, port=PORT, dev_mode=true, init_and_quit=true, rethrow_rerun_exceptions=true) == nothing
            @test Magic.g.test_successfull
        end
    end

    # Tests that throw InvalidArgument
    #-----------------------------------
    tests = [
        # Test that it will fail when given invalid style
        function ()
            set_page_layout("INVALID_STYLE")
        end
        # Test that it will fail when given invalid left_side_bar_position
        function ()
            set_page_layout("wide", left_sidebar_position="INVALID_POSITION")
        end
        # Test that it will fail when given invalid right_side_bar_position
        function ()
            set_page_layout("wide", right_sidebar_position="INVALID_POSITION")
        end
    ]

    @maybe_suppress begin
        for test in tests
            @test_throws Magic.InvalidArgument start_app(test, port=PORT, dev_mode=true, init_and_quit=true, rethrow_rerun_exceptions=true)
        end
    end
end

@testset "container functions input validation and initialization" begin
    @maybe_suppress @info """
    ------------------------------------------------------------------
    Test: container functions input validation and initialization
    ------------------------------------------------------------------------
    """

    @test_throws Magic.IncorrectUsage column()
    @test_throws Magic.IncorrectUsage row()
    @test_throws Magic.IncorrectUsage container()
    @test_throws Magic.IncorrectUsage columns(2)

    # Tests that don't throw exceptions
    #--------------------------------------
    tests = [
        # Test that it will work with css/attribute Dict that has Symbol or
        # String as keys and String or Number as value.
        function ()
            column(css=Dict(:background => "red", "opacity" => 0.5))
            column(attributes=Dict(:id => "foo", "tabindex" => 1))
            row(css=Dict(:background => "red", "opacity" => 0.5))
            row(attributes=Dict(:id => "foo", "tabindex" => 1))
            container(css=Dict(:background => "red", "opacity" => 0.5))
            container(attributes=Dict(:id => "foo", "tabindex" => 1))
            columns((20,80), css=Dict(:background => "red", "opacity" => 0.5))
        end
    ]

    @maybe_suppress begin
        for test in tests
            @test start_app(test, port=PORT, dev_mode=true, init_and_quit=true, rethrow_rerun_exceptions=true) == nothing
        end
    end

    # Tests that throw InvalidArgument
    #-----------------------------------
    tests = [
        # Test that it will work with css/attribute Dict that has Symbol or
        # String as key and String or Number as value.
        function ()
            column(css=Dict(:background => []))
        end
        function ()
            column(attributes=Dict(:id => Dict()))
        end
        function ()
            row(css=Dict(:background => []))
        end
        function ()
            row(attributes=Dict(:id => Dict()))
        end
        function ()
            container(css=Dict(:background => []))
        end
        function ()
            container(attributes=Dict(:id => Dict()))
        end
        function ()
            columns((20,80), css=Dict(:background => []))
        end
    ]

    @maybe_suppress begin
        for test in tests
            @test_throws Magic.InvalidArgument start_app(test, port=PORT, dev_mode=true, init_and_quit=true, rethrow_rerun_exceptions=true)
        end
    end
end

@testset "expander(...) Markdown label" begin
    @maybe_suppress @info """
    ------------------------------------------------------------------
    Test: expander(...) Markdown label
    ------------------------------------------------------------------------
    """

    # Inline Markdown is converted to HTML, without a paragraph wrapper
    @test Magic.inline_markdown_to_html("**bold**") == "<strong>bold</strong>"
    @test Magic.inline_markdown_to_html("`code`") == "<code>code</code>"
    @test Magic.inline_markdown_to_html("[Magic](https://github.com/nidoro/Magic.jl)") == "<a href=\"https://github.com/nidoro/Magic.jl\">Magic</a>"

    # Block Markdown is kept as literal text
    @test Magic.inline_markdown_to_html("1. Introduction") == "1. Introduction"
    @test Magic.inline_markdown_to_html("# Title") == "# Title"
    @test Magic.inline_markdown_to_html("- item") == "- item"

    # Inline HTML passes through
    @test Magic.inline_markdown_to_html("<b>bold</b>") == "<b>bold</b>"

    # A backslash keeps a Markdown character literal
    @test Magic.inline_markdown_to_html("a\\*b\\*") == "a*b*"

    # Material icons are converted to the same element icon() creates
    @test Magic.inline_markdown_to_html(":material/home: Home") == "<mg-icon mg-icon=\"material/home\"></mg-icon> Home"
    @test Magic.inline_markdown_to_html("**:material/star: Star**") == "<strong><mg-icon mg-icon=\"material/star\"></mg-icon> Star</strong>"

    # Unknown, escaped and code span icons, and other colons, are kept as text
    @test Magic.inline_markdown_to_html(":material/not_an_icon_name:") == ":material/not_an_icon_name:"
    @test Magic.inline_markdown_to_html("\\:material/home:") == ":material/home:"
    @test Magic.inline_markdown_to_html("`:material/home:`") == "<code>:material/home:</code>"
    @test Magic.inline_markdown_to_html("Time: 10:30") == "Time: 10:30"

    # The parser used by markdown() also converts icons
    @test occursin("<mg-icon mg-icon=\"material/home\"></mg-icon>", Magic.CommonMark.html(Magic.commonmark_parser()(":material/home: Home")))

    # Blank lines are collapsed, so they don't split raw HTML into paragraphs
    @test Magic.inline_markdown_to_html("<div>a\n\nb</div>") == "<div>a\nb</div>"
    @test Magic.inline_markdown_to_html("a\n  \n\n**b**") == "a\n<strong>b</strong>"

    # Tests that don't throw exceptions
    #--------------------------------------
    tests = [
        # Test that an expander with a Markdown label can be created
        function ()
            expander("**Click** to `expand`") do
                text("Content")
            end
        end,

        # Test that an expander with a Markdown label can be created without a do-block
        function ()
            expander("*Click* to expand")
        end,
    ]

    @maybe_suppress begin
        for test in tests
            @test start_app(test, port=PORT, dev_mode=true, init_and_quit=true, rethrow_rerun_exceptions=true) == nothing
        end
    end
end
