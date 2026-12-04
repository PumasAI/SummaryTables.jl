using SummaryTables
using SummaryTables: Table, SpannedCell, to_docx, CellStyle, DocxDefaults, Em, Pt, em, pt
using SummaryTables: WriteDocx
using SummaryTables: SortingError, Multiple
const W = WriteDocx
using Test

import CategoricalArrays
using DataFrames
using Statistics
using ReferenceTests
using Supposition
using tectonic_jll
using Typst_jll
using ZipFile

# Wrapper type to dispatch to the right `show` implementations.
struct AsMIME{M}
    object
end
Base.show(io::IO, m::AsMIME{M}) where M = show(io, M(), m.object)
function Base.show(io::IO, m::AsMIME{M}) where M <: MIME"text/latex"
    print(io, raw"""
        \documentclass{article}
        \usepackage{threeparttable}
        \usepackage{multirow}
        \usepackage{booktabs}
        \usepackage{xcolor}
        \usepackage{tikz}
        \begin{document}
        """
    )
    show(io, M(), m.object)
    print(io, raw"\end{document}")
end
as_html(object) = AsMIME{MIME"text/html"}(object)
as_latex(object) = AsMIME{MIME"text/latex"}(object)
as_docx(object) = nothing
as_typst(object) = AsMIME{MIME"text/typst"}(object)
as_text(object) = AsMIME{MIME"text/plain"}(object)

function run_reftest(table, path, func)
    path_full = joinpath(@__DIR__, path * extension(func))
    if func === as_docx
        s = @test_nowarn mktempdir() do dir
            tablenode = to_docx(table)
            doc = W.Document(
                W.Body([
                    W.Section([tablenode])
                ]),
                W.Styles([])
            )
            docfile = joinpath(dir, "test.docx")
            W.save(docfile, doc)
            buf = IOBuffer()
            r = ZipFile.Reader(docfile)
            for f in r.files
                println(buf, "#"^30, " ", replace(f.name, "\\" => "/"), " ", "#"^30)
                write(buf, read(f, String))
            end
            close(r)
            String(take!(buf))
        end
        @test_reference path_full s
    else
        @test_reference path_full func(table)
        if func === as_latex
            latex_render_test(path_full)
        end
        if func === as_typst
            typst_render_test(path_full)
        end
    end
end

function latex_render_test(filepath)
    mktempdir() do path
        texpath = joinpath(path, "input.tex")
        pdfpath = joinpath(path, "input.pdf")
        cp(filepath, texpath)
        stderr_path = joinpath(path, "stderr.txt")
        s = success(pipeline(`$(tectonic_jll.tectonic()) $texpath`, stderr = stderr_path))
        if !s
            error("Tectonic render failed\n" * read(stderr_path, String))
        end
        @test isfile(pdfpath)
    end
end

function typst_render_test(filepath)
    mktempdir() do path
        typ_path = joinpath(path, "input.typ")
        pdfpath = joinpath(path, "input.pdf")
        cp(filepath, typ_path)
        run(`$(typst()) compile $typ_path`)
        @test isfile(pdfpath)
    end
end

extension(f::typeof(as_html)) = ".txt"
extension(f::typeof(as_latex)) = ".latex.txt"
extension(f::typeof(as_docx)) = ".docx.txt"
extension(f::typeof(as_typst)) = ".typ.txt"
extension(f::typeof(as_text)) = ".text.txt"

# This can be removed for `@test_throws` once CI only uses Julia 1.8 and up
macro test_throws_message(message::String, exp)
    quote
        threw_exception = false
        try
            $(esc(exp))
        catch e
            threw_exception = true
            @test occursin($message, e.msg) # Currently only works for ErrorException
        end
        @test threw_exception
    end
end

@testset "SummaryTables" begin
    df = DataFrame(
        value1 = 1:8,
        value2 = ["a", "b", "c", "a", "b", "c", "a", "b"],
        group1 = repeat(["a", "b"], inner = 4),
        group3 = repeat(repeat(["c", "d"], inner = 2), 2),
        group2 = repeat(["e", "f"], 4),
    )

    df2 = DataFrame(
        dose = repeat(["1 mg", "50 mg", "5 mg", "10 mg"], 3),
        id = repeat(["5", "50", "8", "10", "1", "80"], inner = 2),
        value = [1, 2, 3, 4, 2, 3, 4, 5, 5, 2, 1, 4],
    )

    unsortable_df = let
        parameters = repeat([
            Concat("T", Subscript("max")),
            Concat("C", Superscript("max")),
            Multiline("One Line", "Another Line")
        ], inner = 4)

        _df = DataFrame(;
            parameters,
            value = eachindex(parameters),
            group = repeat(1:4, 3),
            group2 = repeat(1:2, 6),
        )

        sort!(_df, [:group2, :group])
    end

    df_missing_groups = DataFrame(
        value = 1:6,
        A = ['c', 'c', 'c', 'b', 'b', 'a'],
        B = [4, 2, 8, 2, 4, 4]
    )

    @testset for func in [as_html, as_latex, as_docx, as_typst, as_text]
        reftest(t, path) = @testset "$path" begin
            run_reftest(t, path, func)
        end

        @testset "table_one" begin
            t = table_one(df, [:value1])
            reftest(t, "references/table_one/one_row")

            t = table_one(df, [:value1 => "Value 1"])
            reftest(t, "references/table_one/one_row_renamed")

            t = table_one(df, [:value1, :value2])
            reftest(t, "references/table_one/two_rows")

            t = table_one(df, [:value1, :value2], groupby = [:group1])
            reftest(t, "references/table_one/two_rows_one_group")

            t = table_one(df, [:value1, :value2], groupby = [:group1], show_overall = false) # deprecated
            reftest(t, "references/table_one/two_rows_one_group_show_overall_false")

            t = table_one(df, [:value1, :value2], groupby = [:group1], show_total = false)
            reftest(t, "references/table_one/two_rows_one_group_show_total_false")

            t = table_one(df, [:value1, :value2], groupby = [:group1, :group2])
            reftest(t, "references/table_one/two_rows_two_groups")

            t = table_one(df, [:value1], groupby = [:group1, :group2], show_pvalues = true)
            reftest(t, "references/table_one/one_row_two_groups_pvalues")

            t = table_one(df, [:value1], groupby = [:group1], show_pvalues = true, show_tests = true, show_confints = true)
            reftest(t, "references/table_one/one_row_one_group_pvalues_tests_confints")

            t = table_one(df, [:value1], groupby = [:group1], show_pvalues = true, show_tests = true, show_confints = true, nonnormal = [:value1])
            reftest(t, "references/table_one/one_row_one_group_nonnormal_pvalues_tests_confints")

            t = table_one(df, [:value1], groupby = [:group1], show_pvalues = true, show_tests = false, show_confints = false)
            reftest(t, "references/table_one/one_row_one_group_pvalues_no_tests_or_confints")

            df_with_two_cats = hcat(df, DataFrame(value3 = repeat(["A", "B"], 4))) # for fisher exact
            t = table_one(df_with_two_cats, [:value1, :value2, :value3], groupby = [:group1], show_pvalues = true, show_tests = true, show_confints = true)
            reftest(t, "references/table_one/multiple_rows_one_group_pvalues_tests_confints")

            t = table_one(df, [:value1, :value2], groupby = [:group1, :group2], group_totals = [:group2])
            reftest(t, "references/table_one/group_totals_two_groups_one_total")

            t = table_one(df, [:value1, :value2], groupby = [:group1, :group2, :group3], group_totals = [:group3], show_n = true)
            reftest(t, "references/table_one/group_totals_three_groups_one_total_level_three")

            t = table_one(df, ["value1", "value2"], groupby = ["group1", "group2", "group3"], group_totals = "group2", show_n = true)
            reftest(t, "references/table_one/group_totals_three_groups_one_total_level_two")

            function summarizer(col)
                m = mean(col)
                s = std(col)
                (m => "Mean", s => "SD")
            end

            t = table_one(df, [:value1 => [mean, std => "SD"], :value1 => summarizer])
            reftest(t, "references/table_one/vector_and_function_arguments")

            t = table_one(df2, :value, groupby = :dose)
            reftest(t, "references/table_one/natural_sort_order")

            @test_throws SortingError t = table_one(unsortable_df, [:value], groupby = :parameters)
            t = table_one(unsortable_df, [:value], groupby = :parameters, sort = false)
            reftest(t, "references/table_one/sort_false")

            t = table_one(
                (;
                    empty = Union{Float64,Missing}[missing, missing, missing, 1, 2, 3],
                    group = [1, 1, 1, 2, 2, 2]
                ),
                [:empty],
                groupby = :group
            )
            reftest(t, "references/table_one/all_missing_group")

            data = (; x = [1, 2, 3, 4, 5, 6], y = ["A", "A", "B", "B", "B", "A"], z = ["C", "C", "C", "D", "D", "D"])
            t = table_one(data, :x, groupby = [:y, :z], sort = false)
            reftest(t, "references/table_one/nested_spans_bad_sort")

            data = (;
                category = ["a", "b", "c", "b", missing, "b", "c", "c"],
                group = [1, 1, 1, 1, 2, 2, 2, 2]
            )
            t = table_one(data, [:category], groupby = :group)
            reftest(t, "references/table_one/category_with_missing")

            data = (;
                value = 1:6,
                group1 = ["A", missing, "A", "B", "B", missing],
                group2 = ["D", missing, "D", "D", missing, missing],
            )
            t = table_one(data, [:value], groupby = [:group1, :group2], group_totals = :group2)
            reftest(t, "references/table_one/missing_as_a_group_factor")

            t = table_one(df)
            reftest(t, "references/table_one/single_arg")

            t = table_one(df, groupby = :group1)
            reftest(t, "references/table_one/single_arg_with_groupby")

            df_col_labels = DataFrame(A = 1:4, B = ["a", "b", "a", "b"])
            DataFrames.colmetadata!(df_col_labels, :A, "label", "Value A")
            DataFrames.colmetadata!(df_col_labels, :B, "label", "Value B")
            t = table_one(df_col_labels)
            reftest(t, "references/table_one/col_metadata_labels")

            # Test custom defaults for numeric and categorical analyses
            custom_numeric(col) = col -> (mean(skipmissing(col)) => "Mean",)
            custom_categorical(col) = col -> (length(unique(col)) => "N Unique",)
            SummaryTables.with_defaults(; table_one = (; numeric_default = custom_numeric, categorical_default = custom_categorical)) do
                t = table_one(df, [:value1, :group1])
                reftest(t, "references/table_one/custom_analysis_defaults")
            end

            # Test custom defaults passed via keywords (should produce same result)
            t = table_one(df, [:value1, :group1]; numeric_default = custom_numeric, categorical_default = custom_categorical)
            reftest(t, "references/table_one/custom_analysis_defaults")

            # Custom vector of functions like in normal interface
            t = table_one(df, [:value1, :group1]; numeric_default = [mean, std, minimum => "min"])
            reftest(t, "references/table_one/custom_analysis_defaults_vector_of_funcs")

            # Bools are categorical for table_one
            t = table_one((; bool = [true, false, true, true, missing]))
            reftest(t, "references/table_one/bool_as_categorical")

            join_pages(pt) = reduce(hcat, [i == 1 ? p.table.cells : p.table.cells[:, 2:end] for (i, p) in enumerate(pt.pages)])

            t = table_one(df, [:value1], groupby = [:group1, :group2], show_pvalues = true)
            pt = table_one(df, [:value1], Pagination(cols = 2), groupby = [:group1, :group2], show_pvalues = true)
            for (i, page) in enumerate(pt.pages)
                reftest(page.table, "references/table_one/pagination_cols=2_$i")
            end
            @test length(pt.pages) == 2
            @test [k.entries for k in pt.pages[2].metadata.cols] == [[:group1 => "b", :group2 => "e"], [:group1 => "b", :group2 => "f"]]
            @test join_pages(pt) == t.cells
            @test sprint(show, MIME"text/plain"(), pt.pages[2].metadata) == """
                TableOnePageMetadata
                  cols:
                    [group1 => b, group2 => e]
                    [group1 => b, group2 => f]"""

            t = table_one(df, [:value1], groupby = [:group1, :group2], group_totals = :group2, show_total = false)
            pt = table_one(df, [:value1], Pagination(cols = 1), groupby = [:group1, :group2], group_totals = :group2, show_total = false)
            @test length(pt.pages) == 4
            @test size(pt.pages[2].table.cells, 2) == 3
            @test join_pages(pt) == t.cells

            pt = table_one(df, Pagination(cols = 1), groupby = :group1)
            @test length(pt.pages) == 2
            @test join_pages(pt) == table_one(df, groupby = :group1).cells

            pt = table_one(df, [:value1], Pagination(cols = 1))
            @test length(pt.pages) == 1
            @test isempty(pt.pages[1].metadata.cols)
            @test pt.pages[1].table.cells == table_one(df, [:value1]).cells

            @test_throws "only accepts `cols`" table_one(df, [:value1], Pagination(rows = 1), groupby = :group1)
        end


        @testset "listingtable" begin
            @test_throws MethodError listingtable(df)

            @test_throws SummaryTables.TooManyRowsError listingtable(df, :value1)
            @test_throws SummaryTables.TooManyRowsError listingtable(df, :value2)
            @test_throws SummaryTables.TooManyRowsError listingtable(df, :value1, rows = [:group1])

            t = listingtable(df, :value1, rows = [:group1, :group2, :group3])
            reftest(t, "references/listingtable/rows_only")

            t = listingtable(df, :value1, cols = [:group1, :group2, :group3])
            reftest(t, "references/listingtable/cols_only")

            t = listingtable(df, :value1, rows = [:group1, :group2], cols = [:group3])
            reftest(t, "references/listingtable/two_rows_one_col")

            t = listingtable(df, :value1, rows = [:group1], cols = [:group2, :group3])
            reftest(t, "references/listingtable/one_row_two_cols")

            t = listingtable(df, :value1,
                rows = [:group1, :group2],
                cols = [:group3],
                summarize_rows = [mean]
            )
            reftest(t, "references/listingtable/summarize_end_rows")

            t = listingtable(df, :value1,
                rows = [:group1, :group2],
                cols = [:group3],
                summarize_rows = [mean, std]
            )
            reftest(t, "references/listingtable/summarize_end_rows_two_funcs")

            t = listingtable(df, :value1,
                rows = [:group1, :group2],
                cols = [:group3],
                summarize_rows = :group2 => [mean]
            )
            reftest(t, "references/listingtable/summarize_last_group_rows")

            t = listingtable(df, "value1",
                rows = ["group1", "group2"],
                cols = ["group3"],
                summarize_rows = "group1" => [mean]
            )
            reftest(t, "references/listingtable/summarize_first_group_rows")

            t = listingtable(df, :value1,
                cols = [:group1, :group2],
                rows = [:group3],
                summarize_cols = [mean, std]
            )
            reftest(t, "references/listingtable/summarize_end_cols_two_funcs")

            t = listingtable(df, :value1,
                cols = [:group1, :group2],
                rows = [:group3],
                summarize_cols = :group2 => [mean]
            )
            reftest(t, "references/listingtable/summarize_last_group_cols")

            t = listingtable(df, :value1,
                cols = [:group1, :group2],
                rows = [:group3],
                summarize_cols = :group1 => [mean]
            )
            reftest(t, "references/listingtable/summarize_first_group_cols")

            t = listingtable(df, :value1 => "Value 1",
                rows = [:group1 => "Group 1", :group2 => "Group 2"],
                cols = [:group3 => "Group 3"],
                summarize_rows = [mean => "Mean", minimum => "Minimum"]
            )
            reftest(t, "references/listingtable/renaming")

            t = listingtable(df, :value1 => "Value 1",
                rows = [:group1],
                cols = [:group2, :group3],
                variable_header = false,
            )
            reftest(t, "references/listingtable/no_variable_header")

            t = listingtable(df2, :value, rows = [:id, :dose])
            reftest(t, "references/listingtable/natural_sort_order")

            t = listingtable(df2, :value, rows = [:id, :dose], summarize_rows = [mean, mean], summarize_cols = [mean, mean])
            reftest(t, "references/listingtable/two_same_summarizers")

            @test_throws SortingError t = listingtable(unsortable_df, :value, rows = :parameters, cols = [:group2, :group])
            t = listingtable(unsortable_df, :value, cols = :parameters, rows = [:group2, :group], sort = false)
            reftest(t, "references/listingtable/sort_false")

            df_excluded = transform(df,
                :value1 => ByRow(v -> v in (2, 7) ? "Reason A" : missing) => :reason_a,
                :value1 => ByRow(v -> v in (5, 7) ? "Reason B" : missing) => :reason_b,
                :value1 => ByRow(v -> v in (3, 7) ? "Note" : missing) => :note,
            )
            values_string(x) = join(x, ",")

            t = listingtable(df_excluded, :value1, rows = [:group1, :group2], cols = :group3,
                summarize_rows = :group1 => [values_string => "Included"],
                summarize_cols = [values_string => "Included"],
                exclude_from_summary = :reason_a)
            reftest(t, "references/listingtable/exclude_from_summary_one_column")

            t = listingtable(df_excluded, :value1, rows = [:group1, :group2], cols = :group3,
                summarize_rows = [values_string => "Included", length => "N"],
                exclude_from_summary = ["reason_a", :reason_b],
                exclusion_prefix = "")
            reftest(t, "references/listingtable/exclude_from_summary_two_columns")

            t = listingtable(df_excluded, :value1, rows = [:group1, :group2], cols = :group3,
                summarize_rows = [values_string => "Included"],
                annotate = :note,
                exclude_from_summary = :reason_a)
            reftest(t, "references/listingtable/annotate_and_exclude_from_summary")

            @test listingtable(df, :value1, rows = [:group1, :group2], cols = :group3, annotate = [], exclude_from_summary = []).cells ==
                listingtable(df, :value1, rows = [:group1, :group2], cols = :group3).cells

            df_nothing_reason = transform(df, :value1 => ByRow(v -> v == 2 ? nothing : missing) => :reason)
            @test_throws_message "contains `nothing`" listingtable(df_nothing_reason, :value1, rows = [:group1, :group2], cols = :group3, exclude_from_summary = :reason)

            pt = listingtable(df, :value1, Pagination(rows = 1);
                rows = [:group1, :group2], cols = :group3)
            for (i, page) in enumerate(pt.pages)
                reftest(page.table, "references/listingtable/pagination_rows=1_$i")
            end

            pt = listingtable(df, :value1, Pagination(rows = 2);
                rows = [:group1, :group2], cols = :group3)
            for (i, page) in enumerate(pt.pages)
                reftest(page.table, "references/listingtable/pagination_rows=2_$i")
            end

            pt = listingtable(df, :value1, Pagination(cols = 1);
                cols = [:group1, :group2], rows = :group3)
            for (i, page) in enumerate(pt.pages)
                reftest(page.table, "references/listingtable/pagination_cols=1_$i")
            end

            pt = listingtable(df, :value1, Pagination(cols = 2);
                cols = [:group1, :group2], rows = :group3)
            for (i, page) in enumerate(pt.pages)
                reftest(page.table, "references/listingtable/pagination_cols=2_$i")
            end

            pt = listingtable(df, :value1, Pagination(rows = 1, cols = 2);
                cols = [:group1, :group2], rows = :group3)
            for (i, page) in enumerate(pt.pages)
                reftest(page.table, "references/listingtable/pagination_rows=1_cols=2_$i")
            end

            if func === as_html
                reftest(pt, "references/paginated_table_interactive")
            end

            pt = listingtable(df, :value1, Pagination(rows = 1);
                rows = [:group1, :group2], cols = :group3, summarize_rows = [mean, std])
            @test length(pt.pages) == 1
            for (i, page) in enumerate(pt.pages)
                reftest(page.table, "references/listingtable/pagination_rows=2_summarized_$i")
            end

            pt = listingtable(df, :value1, Pagination(rows = 1);
                rows = [:group1, :group2], cols = :group3, summarize_rows = :group2 => [mean, std])
            @test length(pt.pages) == 4
            for (i, page) in enumerate(pt.pages)
                reftest(page.table, "references/listingtable/pagination_rows=2_summarized_grouplevel_2_$i")
            end

            pt = listingtable(df, :value1, Pagination(rows = 1);
                rows = [:group1, :group2], cols = :group3, summarize_rows = :group1 => [mean, std])
            @test length(pt.pages) == 2
            for (i, page) in enumerate(pt.pages)
                reftest(page.table, "references/listingtable/pagination_rows=2_summarized_grouplevel_1_$i")
            end

            t = listingtable(df_missing_groups, :value, rows = :A, cols = :B)
            reftest(t, "references/listingtable/missing_groups")

            # Test label metadata
            df_with_labels = DataFrame(A = 1:4, B = ["a", "b", "a", "b"], C = ["x", "x", "y", "y"])
            DataFrames.colmetadata!(df_with_labels, :A, "label", "Value A")
            DataFrames.colmetadata!(df_with_labels, :B, "label", "Value B")
            DataFrames.colmetadata!(df_with_labels, :C, "label", "Group C")

            t = listingtable(df_with_labels, :A, rows = [:C], cols = [:B])
            reftest(t, "references/listingtable/label_metadata")

            # Manual labels should override metadata
            t = listingtable(df_with_labels, :A => "Custom A", rows = [:C => "Custom C"], cols = [:B])
            reftest(t, "references/listingtable/label_metadata_override")
        end

        @testset "summarytable" begin
            @test_throws ArgumentError("No summary analyses defined.") t = summarytable(df, :value1)

            t = summarytable(df, :value1, summary = [mean])
            reftest(t, "references/summarytable/no_group_one_summary")

            t = summarytable(df, :value1, summary = [mean, std => "SD"])
            reftest(t, "references/summarytable/no_group_two_summaries")

            t = summarytable(df, :value1, rows = [:group1 => "Group 1"], summary = [mean])
            reftest(t, "references/summarytable/one_rowgroup_one_summary")

            t = summarytable(df, :value1, rows = [:group1 => "Group 1"], summary = [mean, std])
            reftest(t, "references/summarytable/one_rowgroup_two_summaries")

            t = summarytable(df, :value1, rows = [:group1 => "Group 1"], cols = [:group2 => "Group 2"], summary = [mean])
            reftest(t, "references/summarytable/one_rowgroup_one_colgroup_one_summary")
            
            t = summarytable(df, :value1, rows = [:group1 => "Group 1"], cols = [:group2 => "Group 2"], summary = [mean, std])
            reftest(t, "references/summarytable/one_rowgroup_one_colgroup_two_summaries")

            t = summarytable(df, :value1, rows = [:group1 => "Group 1", :group2], cols = [:group3 => "Group 3"], summary = [mean, std])
            reftest(t, "references/summarytable/two_rowgroups_one_colgroup_two_summaries")

            t = summarytable(df, "value1", rows = ["group1" => "Group 1", "group2"], cols = ["group3" => "Group 3"], summary = [mean, std], variable_header = false)
            reftest(t, "references/summarytable/two_rowgroups_one_colgroup_two_summaries_no_header")  
            
            t = summarytable(df, :value1, summary = [mean, mean])
            reftest(t, "references/summarytable/two_same_summaries")  

            t = summarytable(df2, :value, rows = [:id, :dose], summary = [mean])
            reftest(t, "references/summarytable/natural_sort_order")

            @test_throws SortingError t = summarytable(unsortable_df, :value, rows = :parameters, cols = [:group2, :group], summary = [mean])
            t = summarytable(unsortable_df, :value, cols = :parameters, rows = [:group2, :group], summary = [mean], sort = false)
            reftest(t, "references/summarytable/sort_false")

            t = summarytable(df_missing_groups, :value, rows = :A, cols = :B, summary = [sum])
            reftest(t, "references/summarytable/missing_groups")

            df_with_labels = DataFrame(A = 1:4, B = ["a", "b", "a", "b"], C = ["x", "x", "y", "y"])
            DataFrames.colmetadata!(df_with_labels, :A, "label", "Value A")
            DataFrames.colmetadata!(df_with_labels, :B, "label", "Value B")
            DataFrames.colmetadata!(df_with_labels, :C, "label", "Group C")
            t = summarytable(df_with_labels, :A, rows = [:B, :C], summary = [only])
            reftest(t, "references/summarytable/column_label_metadata")

            pt = summarytable(df, :value1, Pagination(cols = 1); rows = [:group1], cols = [:group2], summary = [mean, std])
            for (i, page) in enumerate(pt.pages)
                reftest(page.table, "references/summarytable/pagination_cols=1_$i")
            end

            pt = summarytable(df, :value1, Pagination(rows = 1); rows = [:group1, :group2], cols = [:group3], summary = [mean, std])
            @test length(pt.pages) == 4
            @test [k.entries for k in pt.pages[2].metadata.rows] == [[:group1 => "a", :group2 => "f"]]
            @test pt.pages[2].metadata.cols == []
            for (i, page) in enumerate(pt.pages)
                reftest(page.table, "references/summarytable/pagination_rows=1_$i")
            end

            pt = summarytable(df, :value1, Pagination(rows = 2, cols = 1); rows = [:group1, :group2], cols = [:group3], summary = [mean])
            @test length(pt.pages) == 4
            @test [k.entries for k in pt.pages[3].metadata.rows] == [[:group1 => "b", :group2 => "e"], [:group1 => "b", :group2 => "f"]]
            @test [k.entries for k in pt.pages[3].metadata.cols] == [[:group3 => "c"]]

            @test_throws "only accepts `rows` and `cols`" summarytable(df, :value1, Pagination(pages = 1); rows = :group1, summary = [mean])
        end

        @testset "simple table" begin
            t = simple_table(df)
            reftest(t, "references/simple_table/no_args")

            t = simple_table(df, [:value1, :group3, :group1])
            reftest(t, "references/simple_table/three_cols")

            t = simple_table(df, [:value1, :group3, :group1]; halign = :left)
            reftest(t, "references/simple_table/three_cols_halign_left")

            t = simple_table(df, [:value1, :group3, :group1]; halign = [:left, :center, :right])
            reftest(t, "references/simple_table/three_cols_halign_left_center_right")

            t = simple_table(df, [:value1, :group3, :group1]; subheaders = ["Sub1", "Sub2", "Sub3"])
            reftest(t, "references/simple_table/three_cols_subheaders")
            
            t = simple_table(df, [:value1, :group3, :group1]; halign = [:left, :center, :right], subheaders = ["Sub1", "Sub2", "Sub3"])
            reftest(t, "references/simple_table/three_cols_subheaders_and_haligns")

            t = simple_table(df, ["value1", :group3 => "Group 3", :group1 => Annotated("Group 1", "is annotated")])
            reftest(t, "references/simple_table/three_cols_with_names")

            df_with_labels = DataFrame(A = 1:4, B = ["a", "b", "a", "b"], C = ["x", "x", "y", "y"])
            DataFrames.colmetadata!(df_with_labels, :A, "label", "Value A")
            DataFrames.colmetadata!(df_with_labels, :B, "label", "Value B")
            DataFrames.colmetadata!(df_with_labels, :C, "label", "Group C")
            t = simple_table(df_with_labels)
        end

        @testset "overview_table" begin
            _df = (;
                continuous = [missing; 1:99; 99],
                categorical = [missing; fill("A", 35); fill("B", 25); fill("C", 40)],
            )

            t = overview_table(_df)
            reftest(t, "references/overview_table/basic")

            _df = (;
                categorical = reduce(vcat, [fill(str, i) for (str, i) in zip(string.('A':'Z'), (1:26) .^ 2)])
            )
            t = overview_table(_df)
            reftest(t, "references/overview_table/categories_exceeded")

            t = overview_table(_df; max_categories = 5)
            reftest(t, "references/overview_table/max_categories_5")

            _df = DataFrame(a = [1, 2, 3], b = ["A", "B", "C"])
            DataFrames.colmetadata!(_df, :a, "label", "Label for a")
            DataFrames.colmetadata!(_df, :a, "other_label", "Other label for a")
            t = overview_table(_df)
            reftest(t, "references/overview_table/default_label_metadata_key")

            # Test deprecated label_metadata_key still works
            t = overview_table(_df; label_metadata_key = "other_label")
            reftest(t, "references/overview_table/other_label_metadata_key")

            _df_mis = DataFrame(floatmissing = Union{Float64,Missing}[missing, missing, missing], justmissing = [missing, missing, missing])
            t = overview_table(_df_mis)
            reftest(t, "references/overview_table/only_missings")
        end

        @testset "annotations" begin
            t = Table(
                [
                    SpannedCell(1, 1, Annotated("A", "Note 1")),
                    SpannedCell(1, 2, Annotated("B", "Note 2")),
                    SpannedCell(2, 1, Annotated("C", "Note 3")),
                    SpannedCell(2, 2, Annotated("D", "Note 1")),
                ],
                nothing,
                nothing,
            )
            reftest(t, "references/annotations/automatic_annotations")
            t = Table(
                [
                    SpannedCell(1, 1, Annotated("A", "Note 1", label = "X")),
                    SpannedCell(1, 2, Annotated("B", "Note 2", label = "Y")),
                    SpannedCell(2, 1, Annotated("C", "Note 3")),
                    SpannedCell(2, 2, Annotated("D", "Note 4")),
                ],
                nothing,
                nothing,
            )
            reftest(t, "references/annotations/manual_annotations")

            t = Table(
                [
                    SpannedCell(1, 1, Annotated("A", "Note 1", label = "A")),
                    SpannedCell(1, 2, Annotated("A", "Note 1", label = "B")),
                ],
                nothing,
                nothing,
            )
            if func !== as_docx # TODO needs logic rework for this backend
                @test_throws_message "Found the same annotation" show(devnull, func(t))
            end

            t = Table(
                [
                    SpannedCell(1, 1, Annotated("A", "Note 1", label = "A")),
                    SpannedCell(1, 2, Annotated("A", "Note 2", label = "A")),
                ],
                nothing,
                nothing,
            )
            if func !== as_docx # TODO needs logic rework for this backend
                @test_throws_message "Found the same label" show(devnull, func(t))
            end

            t = Table(
                [
                    SpannedCell(1, 1, Annotated(0.1235513245, "Note 1", label = "A")),
                ],
                nothing,
                nothing,
            )
            reftest(t, "references/annotations/annotated_float")

            t = Table([
                Cell(Annotated("A", Multiple("Note 1", "Note 2"))) Cell(Annotated("B", Multiple("Note 3", "Note 5"), label = Multiple("X", SummaryTables.AutoNumbering())))
                Cell(Annotated("C", Multiple("Note 4"), label = nothing)) Cell(Annotated("D", Multiple()))
            ])
            reftest(t, "references/annotations/multiple_annotations")

            @test_throws_message "2 annotations but 1 labels" Annotated("A", Multiple("Note 1", "Note 2"), label = Multiple("X"))
            @test_throws_message "must be `AutoNumbering()`, `nothing` or a `Multiple`" Annotated("A", Multiple("Note 1", "Note 2"), label = "X")
        end

        @testset "manual footnotes" begin
            for linebreak_footnotes in [true, false]
                t = Table(
                    [
                        SpannedCell(1, 1, "Cell 1"),
                        SpannedCell(1, 2, "Cell 2"),
                    ];
                    footnotes = ["First footnote.", "Second footnote."],
                    linebreak_footnotes,
                )
                reftest(t, "references/manual_footnotes/footnotes_linebreaks_$linebreak_footnotes")

                t = Table(
                    [
                        SpannedCell(1, 1, Annotated("Cell 1", "Note 1")),
                        SpannedCell(1, 2, "Cell 2"),
                    ];
                    footnotes = ["First footnote.", "Second footnote."],
                    linebreak_footnotes,
                )
                reftest(t, "references/manual_footnotes/footnotes_and_annotated_linebreaks_$linebreak_footnotes")
            end
        end

        @testset "Replace" begin
            t = Table(
                [
                    SpannedCell(1, 1, missing),
                    SpannedCell(1, 2, missing),
                    SpannedCell(2, 1, 1),
                    SpannedCell(2, 2, 2),
                ],
                nothing,
                nothing,
                postprocess = [ReplaceMissing()]
            )
            reftest(t, "references/replace/replacemissing_default")

            t = Table(
                [
                    Cell(Concat(missing, ", ", missing)) Cell(Multiline(Superscript(missing), Subscript(missing), Styled(Concat("styled ", missing); color = "#FF0000", bold = true)));
                    Cell(1) Cell(2);
                ],
                postprocess = [ReplaceMissing()]
            )
            reftest(t, "references/replace/replacemissing_nested")

            t = Table(
                [
                    SpannedCell(1, 1, missing),
                    SpannedCell(1, 2, nothing),
                    SpannedCell(2, 1, 1),
                    SpannedCell(2, 2, 2),
                ],
                nothing,
                nothing,
                postprocess = [ReplaceMissing(with = "???")]
            )
            reftest(t, "references/replace/replacemissing_custom")

            t = Table(
                [
                    SpannedCell(1, 1, missing),
                    SpannedCell(1, 2, nothing),
                    SpannedCell(2, 1, 1),
                    SpannedCell(2, 2, 2),
                ],
                nothing,
                nothing,
                postprocess = [Replace(x -> x isa Int, "an Int was here")]
            )
            reftest(t, "references/replace/replace_predicate_value")

            t = Table(
                [
                    SpannedCell(1, 1, missing),
                    SpannedCell(1, 2, nothing),
                    SpannedCell(2, 1, 1),
                    SpannedCell(2, 2, 2),
                ],
                nothing,
                nothing,
                postprocess = [Replace(x -> x isa Int, x -> x + 10)]
            )
            reftest(t, "references/replace/replace_predicate_function")
        end

        @testset "Global rounding" begin
            cells = [
                SpannedCell(1, 1, sqrt(2)),
                SpannedCell(1, 2, 12352131.000001),
                SpannedCell(2, 1, sqrt(11251231251243123)),
                SpannedCell(2, 2, sqrt(0.00000123124)),
                SpannedCell(3, 1, Concat(1.23456, " & ", 0.0012345)),
                SpannedCell(3, 2, Multiline(1.23456, 0.0012345)),
            ]
            t = Table(
                cells,
                nothing,
                nothing,
            )
            reftest(t, "references/global_rounding/default")

            t = Table(
                cells,
                nothing,
                nothing,
                round_mode = nothing,
            )
            reftest(t, "references/global_rounding/no_rounding")
            
            for round_mode in [:auto, :sigdigits, :digits]
                for trailing_zeros in [true, false]
                    for round_digits in [1, 3]
                        t = Table(
                            cells,
                            nothing,
                            nothing;
                            round_mode,
                            trailing_zeros,
                            round_digits
                        )
                        reftest(t, "references/global_rounding/$(round_mode)_$(trailing_zeros)_$(round_digits)")

                        SummaryTables.with_defaults(; round_mode, trailing_zeros, round_digits) do
                            t2 = Table(cells)
                            # same reftest, just via defaults
                            reftest(t, "references/global_rounding/$(round_mode)_$(trailing_zeros)_$(round_digits)")
                        end
                    end
                end
            end
        end

        @testset "NumberFormat rendering" begin
            cells = [
                Cell(1.5e18)  Cell(0.5)
                Cell(2.34e-7) Cell(1.0)
            ]
            t = Table(cells, number_format = NumberFormat(exponent_style = :x10))
            reftest(t, "references/number_format/x10")

            cells = [
                Cell(5432.1)    Cell(1_230_000.0)
                Cell(999_999.9) Cell(0.75)
            ]
            t = Table(cells, number_format = NumberFormat(magnitudes = :financial))
            reftest(t, "references/number_format/magnitudes_financial")

            t = Table(cells, number_format = NumberFormat(magnitudes = :si, suffix = "B", digits = 4))
            reftest(t, "references/number_format/magnitudes_si")

            cells = [
                Cell(0.123)  Cell(0.4567)
                Cell(0.891)  Cell(0.5)
            ]
            t = Table(cells, number_format = NumberFormat(scale = 100, suffix = " %", mode = :digits, digits = 1))
            reftest(t, "references/number_format/scale_percent")

            cells = [
                Cell(0.0004)  Cell(0.5)
                Cell(0.9999)  Cell(0.001)
            ]
            t = Table(cells, number_format = NumberFormat(mode = :digits, digits = 3, lower_limit = 0.001, upper_limit = 0.99))
            reftest(t, "references/number_format/limits")
        end

        @testset "Character escaping" begin
            cells = [
                SpannedCell(1, 1, "& % \$ # _ { } ~ ^ \\ < > \" ' @ ` [ ] . + -")
            ]
            t = Table(
                cells,
                nothing,
                nothing,
            )
            reftest(t, "references/character_escaping/problematic_characters")
        end

        @testset "Merged cells with special values" begin
            contents = [
                Multiline("A", "B"),
                Superscript("Sup"),
                Subscript("Sub"),
                Concat("A", "B"),
                Annotated("Label", "Annotation"),
            ]
            cells = Cell.(contents, merge = true)
            t = Table(hcat(cells, cells))
            reftest(t, "references/merged_cells/custom_datatypes")
        end

        @testset "Styles" begin
            cells = [
                SpannedCell(1, 1, "Row 1"),
                SpannedCell(2, 1, "Row 2"),
                SpannedCell(3, 1, "Row 3"),
                SpannedCell(1:3, 2, "top", CellStyle(valign = :top)),
                SpannedCell(1:3, 3, "center", CellStyle(valign = :center)),
                SpannedCell(1:3, 4, "bottom", CellStyle(valign = :bottom)),
            ]
            t = Table(
                cells,
                nothing,
                nothing,
            )
            reftest(t, "references/styles/valign")
        end

        @testset "Row and column gaps" begin
            if func !== as_docx # TODO needs logic rework for this backend
                t = Table([SpannedCell(1, 1, "Row 1")], rowgaps = [1 => 5.0])
                @test_throws_message "No row gaps allowed for a table with one row" show(devnull, func(t))
                t = Table([SpannedCell(1, 1, "Column 1")], colgaps = [1 => 5.0])
                @test_throws_message "No column gaps allowed for a table with one column" show(devnull, func(t))
                t = Table([SpannedCell(1, 1, "Row 1"), SpannedCell(2, 1, "Row 2")], rowgaps = [1 => 5.0, 2 => 5.0])
                @test_throws_message "A row gap index of 2 is invalid for a table with 2 rows" show(devnull, func(t))
                t = Table([SpannedCell(1, 1, "Column 1"), SpannedCell(1, 2, "Column 2")], colgaps = [1 => 5.0, 2 => 5.0])
                @test_throws_message "A column gap index of 2 is invalid for a table with 2 columns" show(devnull, func(t))
                t = Table([SpannedCell(1, 1, "Row 1"), SpannedCell(2, 1, "Row 2")], rowgaps = [0 => 5.0])
                @test_throws_message "A row gap index of 0 is invalid, must be at least 1" show(devnull, func(t))
                t = Table([SpannedCell(1, 1, "Column 1"), SpannedCell(1, 2, "Column 2")], colgaps = [0 => 5.0])
                @test_throws_message "A column gap index of 0 is invalid, must be at least 1" show(devnull, func(t))
            end
            t = Table([SpannedCell(i, j, "$i, $j") for i in 1:4 for j in 1:4], rowgaps = [1 => 4.0, 2 => 8.0], colgaps = [2 => 4.0, 3 => 8.0])
            reftest(t, "references/row_and_column_gaps/singlecell")
            t = Table([SpannedCell(2:4, 1, "Spanned rows"), SpannedCell(1, 2:4, "Spanned columns")], rowgaps = [1 => 4.0], colgaps = [2 => 4.0])
            reftest(t, "references/row_and_column_gaps/spanned_cells")
        end

        @testset "table style" begin
            cells = [
                SpannedCell(1, 1:2, "Header", CellStyle(border_bottom = true)),
                SpannedCell(2, 1, "Body 1"),
                SpannedCell(2, 2, "Body 2"),
                SpannedCell(3, 1, "Body 3"),
                SpannedCell(3, 2, "Body 4"),
            ]
            t = Table(cells, 1, nothing;
                footnotes = ["A footnote."],
                outer_rule_width = 2pt,
                inner_rule_width = 0.2em,
                cell_rule_width = 1pt,
                column_padding = 2em,
                row_padding = 0.5em,
                footnote_size = 12pt,
                footnote_halign = :right,
            )
            reftest(t, "references/table_style/custom")
        end

        @testset "Styled" begin
            conc = Cell(
                Annotated(
                    Concat(Styled("Red", color = "#FF0000"), " and ", Styled("Blue", color = "#0000FF")),
                    Concat("This annotation should have ", Styled("italics"; italic=true)),
                    label = Styled("Orange", color = "#FFAA00", bold = true)
                )
            )
            all = Cell(Styled("Green, bold, italic, underlined", color = "#00CC00", bold = true, italic = true, underline = true))
            nested = Cell(Styled(SummaryTables.Concat(Styled("Nested red ", color = "#FF0000"), "and blue"), color = "#0000FF"))
            number = Cell(Styled(sin(1.4), color = "#ABCDEF"))
            tbl = Table([ 
                conc all; 
                nested number; 
            ];
                footnotes=[
                    Concat("This footnote should have ", Styled("bold"; bold=true))
                ]
            )
            reftest(tbl, "references/styled/example")
        end

        @testset "annotation label style" begin
            tbl = Table([Cell(Annotated("$row$col", "annotation $row$col")) for row in 1:4, col in 'A':'C'])
            for style in [:letters_lower, :letters_upper, :roman_lower, :roman_upper, :numbers]
                SummaryTables.with_defaults(; annotation_labels = style) do
                    reftest(tbl, "references/defaults/annotation_labels_$style")
                end
            end

            tbl = Table([Cell(Annotated("$row$col", "annotation $row$col")) for row in 1:1, col in 'A':'C'])
            SummaryTables.with_defaults(annotation_labels = ["*", "†", "‡"]) do
                reftest(tbl, "references/defaults/annotation_labels_custom")
            end

            SummaryTables.with_defaults(annotation_labels = ["*", "†"]) do
                @test_throws "provides 2 labels, but 3 labels are needed" repr("text/html", tbl)
            end
        end

        @testset "typst specific" begin
            if func === as_typst
                @testset "Open square bracket" begin
                    tbl = Table([Cell("[");;])
                    reftest(tbl, "references/typst/open_square_bracket")
                end
            end
        end
    end
end


@testset "table_one p-values with a level absent from a group" begin
    df = DataFrame(group = ["A", "A", "A", "B", "B", "B"], value = ["x", "y", "z", "x", "y", "y"])
    plain = sprint(show, MIME"text/plain"(), table_one(df, [:value]; groupby = :group, show_pvalues = true))
    df.value = CategoricalArrays.categorical(df.value)
    categorical = sprint(show, MIME"text/plain"(), table_one(df, [:value]; groupby = :group, show_pvalues = true))
    @test plain == categorical
end

@testset "auto rounding" begin
    @test SummaryTables.auto_round(        1234567, target_digits = 4) == 1.235e6
    @test SummaryTables.auto_round(       123456.7, target_digits = 4) == 123457
    @test SummaryTables.auto_round(       12345.67, target_digits = 4) == 12346
    @test SummaryTables.auto_round(       1234.567, target_digits = 4) == 1235
    @test SummaryTables.auto_round(       123.4567, target_digits = 4) == 123.5
    @test SummaryTables.auto_round(       12.34567, target_digits = 4) == 12.35
    @test SummaryTables.auto_round(       1.234567, target_digits = 4) == 1.235
    @test SummaryTables.auto_round(      0.1234567, target_digits = 4) == 0.1235
    @test SummaryTables.auto_round(     0.01234567, target_digits = 4) == 0.01235
    @test SummaryTables.auto_round(    0.001234567, target_digits = 4) == 0.001235
    @test SummaryTables.auto_round(   0.0001234567, target_digits = 4) == 0.0001235
    @test SummaryTables.auto_round(  0.00001234567, target_digits = 4) == 1.235e-5
    @test SummaryTables.auto_round( 0.000001234567, target_digits = 4) == 1.235e-6
    @test SummaryTables.auto_round(0.0000001234567, target_digits = 4) == 1.235e-7

    @test SummaryTables.auto_round(0.1, target_digits = 4) == 0.1
    @test SummaryTables.auto_round(0.0, target_digits = 4) == 0
    @test SummaryTables.auto_round(1.0, target_digits = 4) == 1
end

@testset "Formatted float strings" begin
    RF(x, digits, mode, trailing_zeros) = SummaryTables.FormattedFloat(x, NumberFormat(; digits, mode, trailing_zeros, exponent_style = :e))
    str(rf) = sprint(io -> SummaryTables._showas(io, MIME"text"(), rf))

    x = 0.006789
    
    @test str(RF(x, 3, :auto, true)) == "0.00679"
    @test str(RF(x, 3, :sigdigits, true)) == "6.79e-3"
    @test str(RF(x, 3, :digits, true)) == "0.007"

    @test str(RF(x, 2, :auto, true)) == "0.0068"
    @test str(RF(x, 2, :sigdigits, true)) == "6.8e-3"
    @test str(RF(x, 2, :digits, true)) == "0.01"

    x = 0.120

    @test str(RF(x, 3, :auto, true)) == "0.120"
    @test str(RF(x, 3, :sigdigits, true)) == "0.120"
    @test str(RF(x, 3, :digits, true)) == "0.120"

    @test str(RF(x, 3, :auto, false)) == "0.12"
    @test str(RF(x, 3, :sigdigits, false)) == "0.12"
    @test str(RF(x, 3, :digits, false)) == "0.12"

    x = 1.0

    @test str(RF(x, 3, :auto, true)) == "1.00"
    @test str(RF(x, 3, :sigdigits, true)) == "1.00"
    @test str(RF(x, 3, :digits, true)) == "1.000"

    @test str(RF(x, 3, :auto, false)) == "1"
    @test str(RF(x, 3, :sigdigits, false)) == "1"
    @test str(RF(x, 3, :digits, false)) == "1"

    x = 12345678.910

    @test str(RF(x, 3, :auto, true)) == "1.23e7"
    @test str(RF(x, 3, :sigdigits, true)) == "1.23e7"
    @test str(RF(x, 3, :digits, true)) == "12345678.910"

    @test str(RF(x, 3, :auto, false)) == "1.23e7"
    @test str(RF(x, 3, :sigdigits, false)) == "1.23e7"
    @test str(RF(x, 3, :digits, false)) == "12345678.91"

    @test str(RF(1.0e8, 3, :auto, false)) == "1e8"
    @test str(RF(1.0e8, 3, :auto, true)) == "1.00e8"
    @test str(RF(-1.0, 3, :auto, false)) == "-1"
    @test str(RF(-0.0001, 3, :digits, false)) == "0"
    @test str(RF(-0.0001, 3, :digits, true)) == "0.000"
end

@testset "Trailing zeros per mode" begin
    str(x, fmt) = sprint(io -> SummaryTables._showas(io, MIME"text"(), fmt(x)))

    mode_auto = NumberFormat(digits = 3)
    mode_sigdigits = NumberFormat(digits = 3, mode = :sigdigits)
    mode_digits = NumberFormat(digits = 3, mode = :digits)

    @test str(1.5, mode_auto) == "1.5"
    @test str(1.5, mode_sigdigits) == "1.50"
    @test str(1.5, mode_digits) == "1.500"

    @test str(0.7, mode_sigdigits) == "0.700"
    @test str(1234.0, mode_sigdigits) == "1.23 × 10³"
    @test str(0.0, mode_sigdigits) == "0.00"
    @test str(8.7e-6, NumberFormat(digits = 3, mode = :sigdigits, exponent_style = :e)) == "8.70e-6"

    @test str(1.5, NumberFormat(digits = 3, mode = :sigdigits, trailing_zeros = false)) == "1.5"
    @test str(1.5, NumberFormat(digits = 3, trailing_zeros = true)) == "1.50"

    @test_throws "Invalid trailing_zeros" NumberFormat(trailing_zeros = :yes)
end

@testset "Exponent thresholds" begin
    str(x, fmt) = sprint(io -> SummaryTables._showas(io, MIME"text"(), fmt(x)))

    sigdigits = NumberFormat(digits = 3, mode = :sigdigits, exponent_style = :e)
    @test [str(x, sigdigits) for x in (12340, 1234, 123.4, 12.34, 1.234, 0.1234, 0.01234)] ==
        ["1.23e4", "1.23e3", "123", "12.3", "1.23", "0.123", "1.23e-2"]
    @test str(0.0, sigdigits) == "0.00"
    @test str(-1234.0, sigdigits) == "-1.23e3"
    @test str(1234.0, NumberFormat(digits = 3, mode = :digits, exponent_thresholds = (-1, :digits))) == "1234.000"

    lenient = NumberFormat(digits = 3, mode = :sigdigits, exponent_style = :e, exponent_thresholds = (-4, 6))
    @test [str(x, lenient) for x in (1234, 0.01234)] == ["1230", "0.0123"]

    default = NumberFormat(digits = 3, exponent_style = :e)
    @test str(999999.4, default) == "999999"
    @test str(999999.6, default) == "1e6"
    @test str(0.0001234, default) == "0.000123"
    @test str(0.00001234, default) == "1.23e-5"

    never = NumberFormat(digits = 3, exponent_style = :e, exponent_thresholds = (nothing, nothing))
    @test str(1.5e8, never) == "150000000"
    @test str(1.5e-8, never) == "0.000000015"

    lower_off = NumberFormat(digits = 3, exponent_style = :e, exponent_thresholds = (nothing, 6))
    @test str(1.5e-8, lower_off) == "0.000000015"
    @test str(1.5e8, lower_off) == "1.5e8"

    huge = NumberFormat(digits = 3, mode = :sigdigits, exponent_style = :e, exponent_thresholds = (nothing, nothing))
    @test str(1.0049999999999999e217, huge) == "1" * "0"^217
    @test str(1234.0, huge) == "1230"

    @test_throws "digits must be 1 or more" str(0.3, NumberFormat(digits = 0, mode = :sigdigits))
    @test_throws "needs a lower and an upper threshold" NumberFormat(exponent_thresholds = (1,))
    @test_throws "lower exponent threshold" NumberFormat(exponent_thresholds = (0.1, 10))
    @test_throws "upper exponent threshold" NumberFormat(exponent_thresholds = (1, :sigdigits))
    @test_throws "the only valid symbol is :auto" NumberFormat(exponent_thresholds = :strict)
    @test_throws "must be larger than the lower threshold" NumberFormat(exponent_thresholds = (10, 1))
end

@testset "Rounding properties" begin
    formatted(x, fmt) = sprint(io -> SummaryTables._showas(io, MIME"text"(), fmt(x)))
    displayed_digits(s) = length(lstrip(filter(isdigit, first(split(s, 'e'))), '0'))

    function last_digit_place(s)
        mantissa, exponent = occursin('e', s) ? split(s, 'e') : (s, "0")
        point = findfirst('.', mantissa)
        decimals = point === nothing ? 0 : length(mantissa) - point
        return BigFloat(10)^(parse(Int, exponent) - decimals)
    end

    function correctly_rounded(x, s, fmt)
        displayed = parse(BigFloat, s)
        # a trailing zero before the point is a placeholder in :sigdigits, so the last
        # printed digit is not necessarily the last significant one
        step = if !iszero(displayed) && fmt.mode === :sigdigits
            BigFloat(10)^(floor(Int, log10(abs(displayed))) - fmt.digits + 1)
        else
            last_digit_place(s)
        end
        # the slack absorbs the binary representation error of decimal ties, which is
        # orders of magnitude smaller than a wrong digit would be
        return abs(BigFloat(x) - displayed) <= step / 2 + step / BigFloat(10)^30
    end

    floats = Data.Floats{Float64}(nans = false, infs = false, minimum = -1e300, maximum = 1e300)
    digitcounts = Data.Integers(1, 8)
    thresholdsets = Data.SampledFrom([nothing, (-4, 6), (-1, :digits), (nothing, nothing), (-2, 3)])
    modes = Data.SampledFrom([:auto, :sigdigits, :digits])

    @check db = false function displays_the_correctly_rounded_value(x = floats, digits = digitcounts, mode = modes,
            trailing_zeros = Data.Booleans(), exponent_thresholds = thresholdsets)
        fmt = NumberFormat(; mode, digits, trailing_zeros, exponent_thresholds, exponent_style = :e)
        correctly_rounded(x, formatted(x, fmt), fmt)
    end

    @check db = false function sigdigits_displays_only_significant_digits(x = floats, digits = digitcounts)
        assume!(!iszero(x))
        fmt = NumberFormat(; mode = :sigdigits, digits, exponent_style = :e)
        displayed_digits(formatted(x, fmt)) == digits
    end

    @check db = false function digits_mode_displays_the_requested_decimals(x = floats, digits = digitcounts)
        fmt = NumberFormat(; mode = :digits, digits, exponent_style = :e)
        s = formatted(x, fmt)
        length(s) - findfirst('.', s) == digits
    end

    @check db = false function formatting_is_idempotent(x = floats, digits = digitcounts, mode = modes,
            trailing_zeros = Data.Booleans(), exponent_thresholds = thresholdsets)
        fmt = NumberFormat(; mode, digits, trailing_zeros, exponent_thresholds, exponent_style = :e)
        s = formatted(x, fmt)
        formatted(parse(Float64, s), fmt) == s
    end
end

@testset "NumberFormat" begin
    str(x, fmt) = sprint(io -> SummaryTables._showas(io, MIME"text"(), fmt(x)))
    html(x, fmt) = sprint(io -> SummaryTables._showas(io, MIME"text/html"(), fmt(x)))

    @test str(1.23456, NumberFormat(digits = 2)) == "1.2"
    @test str(1.23456, NumberFormat(digits = 2, mode = :digits)) == "1.23"
    @test str(1.5, NumberFormat(prefix = "~", suffix = " kg")) == "~1.5 kg"
    @test str(0.4567, NumberFormat(digits = 3, scale = 100, suffix = " %")) == "45.7 %"
    @test str(NaN, NumberFormat(suffix = " %")) == "NaN %"

    @test str(512.0, NumberFormat(magnitudes = :financial)) == "512"
    @test str(5432.1, NumberFormat(magnitudes = :financial)) == "5.43K"
    @test str(-5432.1, NumberFormat(magnitudes = :financial)) == "-5.43K"
    @test str(1_230_000.0, NumberFormat(magnitudes = :financial)) == "1.23M"
    @test str(999_999.9, NumberFormat(magnitudes = :financial)) == "1M"
    @test str(1.5e18, NumberFormat(magnitudes = :financial, exponent_style = :e)) == "1.5e18"
    @test html(1.5e18, NumberFormat(magnitudes = :financial)) == "1.5 × 10<sup>18</sup>"
    @test html(1.0e8, NumberFormat()) == "1 × 10<sup>8</sup>"
    @test str(1.0e8, NumberFormat(exponent_style = :e)) == "1e8"
    @test str(512.0, NumberFormat(magnitudes = :si, suffix = "B")) == "512 B"
    @test str(1_230_000.0, NumberFormat(magnitudes = :si, suffix = "B")) == "1.23 MB"
    @test str(5400.0, NumberFormat(magnitudes = ["", " thousand"])) == "5.4 thousand"

    pvalue = NumberFormat(mode = :digits, digits = 3, lower_limit = 0.001)
    @test str(0.0004, pvalue) == "<0.001"
    @test str(0.001, pvalue) == "0.001"
    @test str(0.5, pvalue) == "0.500"
    @test str(0.94, NumberFormat(digits = 1, upper_limit = 0.9)) == ">0.9"
    @test str(0.9, NumberFormat(digits = 1, upper_limit = 0.9)) == "0.9"
    @test str(0.999, NumberFormat(scale = 100, upper_limit = 99.0, suffix = " %")) == ">99 %"
    @test str(2.0e9, NumberFormat(magnitudes = :financial, upper_limit = 1.0e9)) == ">1B"
    @test html(1.0e-8, NumberFormat(exponent_style = :x10, lower_limit = 1.0e-6)) == "&lt;1 × 10<sup>-6</sup>"

    @test str(1.5, NumberFormat(exponent_style = :x10)) == "1.5"
    @test html(1.5e18, NumberFormat(exponent_style = :x10)) == "1.5 × 10<sup>18</sup>"
    @test html(2.34e-7, NumberFormat(exponent_style = :x10, suffix = " g")) == "2.34 × 10<sup>-7</sup> g"
    @test string(NumberFormat(digits = 2)(1.5e18)) == "1.5 × 10¹⁸"
    @test string(NumberFormat(scale = 100, suffix = " %")(0.4567)) == "45.7 %"

    fmt = NumberFormat(digits = 3, magnitudes = :financial)
    @test str(12400, fmt) == "12.4K"
    @test fmt(true) === true
    @test fmt(missing) === missing
    @test fmt("text") === "text"
    concat = fmt(Concat(1200.0, " and ", 5))
    @test str(0, _ -> concat) == "1.2K and 5"

    @test_throws "Invalid mode" NumberFormat(mode = :roundabout)
    @test_throws "Invalid exponent_style" NumberFormat(exponent_style = :x2)
    @test_throws "Invalid magnitudes preset" NumberFormat(magnitudes = :metric)
    @test_throws "must not be empty" NumberFormat(magnitudes = String[])
    @test_throws "must not be negative" NumberFormat(digits = -1)

    celltext(t, i, j) = sprint(io -> SummaryTables._showas(io, MIME"text"(), SummaryTables.postprocess(t).cells[i, j].value))

    t = Table([Cell(1.23456) Cell(NumberFormat(digits = 5)(1.23456))]; round_digits = 2)
    @test celltext(t, 1, 1) == "1.2"
    @test celltext(t, 1, 2) == "1.2346"

    t = Table([Cell(NumberFormat(suffix = " s")(1.23456));;]; number_format = NumberFormat(digits = 2))
    @test celltext(t, 1, 1) == "1.2 s"

    t = Table([Cell(1.23456);;]; number_format = nothing)
    @test celltext(t, 1, 1) == "1.23456"

    t = Table([Cell(NumberFormat(digits = 5)(1.23456));;]; number_format = nothing)
    @test celltext(t, 1, 1) == "1.2346"

    @test_throws "Cannot pass `number_format`" Table([Cell(1.0);;]; number_format = NumberFormat(), round_digits = 2)
    @test_throws "Cannot set `number_format`" SummaryTables.with_defaults(() -> nothing; number_format = NumberFormat(), round_mode = :digits)
    @test_throws "must be a `NumberFormat` or `nothing`" Table([Cell(1.0);;]; number_format = :auto)

    SummaryTables.with_defaults(number_format = NumberFormat(digits = 1, suffix = "!")) do
        t = Table([Cell(3.14159);;])
        @test celltext(t, 1, 1) == "3!"
        t = Table([Cell(3.14159);;], round_digits = 3)
        @test celltext(t, 1, 1) == "3.14!"
        t = Table([Cell(3.14159);;], number_format = NumberFormat(digits = 3))
        @test celltext(t, 1, 1) == "3.14!"
        t = Table([Cell(3.14159);;], number_format = nothing)
        @test celltext(t, 1, 1) == "3.14159"
    end
    SummaryTables.with_defaults(number_format = nothing) do
        t = Table([Cell(3.14159);;])
        @test celltext(t, 1, 1) == "3.14159"
        t = Table([Cell(3.14159);;], number_format = NumberFormat(digits = 2))
        @test celltext(t, 1, 1) == "3.1"
    end

    df = DataFrame(est = [1.23456, 22.9188], rse = [0.12345, 0.5], n = [1200, 5])
    t = simple_table(df, [
        :est => NumberFormat(digits = 4),
        :rse => NumberFormat(digits = 1, mode = :digits, scale = 100, suffix = " %") => "RSE",
        :n => NumberFormat(magnitudes = :financial),
    ])
    @test SummaryTables.postprocess(t).cells[1, 2].value == "RSE"
    @test [celltext(t, i, j) for i in 2:3, j in 1:3] == ["1.235" "12.3 %" "1.2K"; "22.92" "50.0 %" "5"]
    @test_throws "Expected a `NumberFormat`" simple_table(df, [:est => "Estimate" => NumberFormat()])

    df = DataFrame(x = [1.234567, 2.5], g = ["a", "b"])
    t = listingtable(df, :x; rows = [:g], format = NumberFormat(digits = 2, mode = :digits),
        summarize_rows = [NumberFormat(digits = 4) ∘ mean => "Mean"])
    values = [celltext(t, i, j) for i in 1:4, j in 1:2]
    @test values == ["g" "x"; "a" "1.23"; "b" "2.50"; "Mean" "1.867"]
end

@testset "QuartoNotebookRunner/typst" begin
    t = table_one((; a = 1:3, b = ["A", "B", "C"]))
    qnr = String(repr("QuartoNotebookRunner/typst", t)) # `repr` returns binary if `istextmime(mime)` is not overloaded
    @test qnr == repr("text/typst", t)
end

@testset "Length units" begin
    @test 0.8em == Em(0.8)
    @test 12pt == Pt(12.0)
    @test 3em / 2 == Em(1.5)
    @test 3pt / 2 == Pt(1.5)
    @test SummaryTables.length_string(0.8em) == "0.8em"
    @test SummaryTables.length_string(1.0em) == "1em"
    @test SummaryTables.length_string(2.5pt) == "2.5pt"
    @test SummaryTables.resolve_pt(0.8em, 12) ≈ 9.6
    @test SummaryTables.resolve_pt(9pt, 12) == 9.0
end

@testset "table style settings" begin
    cells = [SpannedCell(1, 1, "A")]
    @test Table(cells; footnote_size = 12pt).style.footnote_size == 12pt
    @test Table(cells; footnote_halign = :right).style.footnote_halign == :right
    @test Table(cells; column_padding = 2em).style.column_padding == 2em
    # unset settings fall back to the global defaults
    t = SummaryTables.with_defaults(() -> Table(cells), footnote_halign = :right, footnote_size = 9pt)
    @test t.style.footnote_halign == :right
    @test t.style.footnote_size == 9pt
    @test Table(cells).style.footnote_halign == :left
end

@testset "indent and gaps as lengths" begin
    @test CellStyle(indent = 1.5em).indent == Em(1.5)
    @test CellStyle(indent = 12pt).indent == Pt(12.0)
    @test CellStyle().indent == Em(0.0)
    @test CellStyle(indent_pt = 8).indent == Pt(8.0) # deprecated, maps to points
    @test_throws "Cannot set both" CellStyle(indent = 1em, indent_pt = 8)
    @test CellStyle(CellStyle(indent = 3pt); bold = true).indent == Pt(3.0)

    cells = [SpannedCell(i, j, "$i") for i in 1:2 for j in 1:2]
    t = Table(cells; rowgaps = [1 => 0.5em], colgaps = [1 => 4.0])
    @test t.rowgaps == [1 => Em(0.5)]
    @test t.colgaps == [1 => Pt(4.0)] # bare number interpreted as points

    ct = Table([SpannedCell(1, 1, "A"), SpannedCell(1, 2, "B", CellStyle(indent = 1.5em))]; colgaps = [1 => 6pt])
    @test occursin("padding-left:calc(3pt + 1.5em);", sprint(show, MIME"text/html"(), ct))
end

@testset "DocxDefaults base_fontsize" begin
    t = Table([SpannedCell(1, 1, "A", CellStyle(border_bottom = true)), SpannedCell(2, 1, "B")], 1, nothing)
    xml(node) = string(WriteDocx.to_xml(node))
    default_xml = xml(to_docx(t))
    @test occursin("w:sz=\"6\"", default_xml) # 0.075em cell rule at 10pt base in eighth-points
    @test occursin("w:sz=\"8\"", default_xml) # 0.1em outer rule
    large_xml = xml(to_docx(t, DocxDefaults(base_fontsize = 20pt)))
    @test occursin("w:sz=\"12\"", large_xml)
    @test occursin("w:sz=\"16\"", large_xml)
    # unset base_fontsize falls back to the global docx theme, also via the NamedTuple form
    themed_xml = SummaryTables.with_defaults(() -> xml(to_docx(t)); docx = (; base_fontsize = 20pt))
    @test occursin("w:sz=\"12\"", themed_xml)
    @test occursin("w:sz=\"16\"", themed_xml)
    @test_throws "must be a `Pt` length" DocxDefaults(base_fontsize = 20)
end

@testset "docx tables ignore host document defaults" begin
    t = Table([SpannedCell(1, 1, "A"), SpannedCell(2, 1, "B")], 1, nothing; footnotes = ["F"])
    xml = string(WriteDocx.to_xml(to_docx(t)))
    @test count("<w:p>", xml) == 6
    @test count("""<w:p><w:pPr><w:spacing w:before="0" w:after="0"/>""", xml) == 6
    @test occursin("""<w:tblLook w:val="0600" w:firstRow="false" w:lastRow="false" w:firstColumn="false" w:lastColumn="false" w:noHBand="true" w:noVBand="true"/></w:tblPr>""", xml)
end

@testset "QuartoNotebookRunner openxml output" begin
    t = Table([SpannedCell(1, 1, "A"), SpannedCell(2, 1, "B")], 1, nothing)
    openxml = sprint(show, MIME"QuartoNotebookRunner/openxml"(), t)
    trailing_paragraph = """<w:p><w:pPr><w:spacing w:before="0" w:after="0" w:line="20" w:lineRule="exact"/><w:rPr><w:sz w:val="2"/></w:rPr></w:pPr></w:p>"""
    @test openxml == string(WriteDocx.to_xml(to_docx(t))) * trailing_paragraph
    @test startswith(openxml, "<w:tbl>")
end

@testset "DocxDefaults width" begin
    t = Table([SpannedCell(1, 1, "A"), SpannedCell(2, 1, "B")], 1, nothing)
    xml(node) = string(WriteDocx.to_xml(node))
    @test !occursin("w:tblW", xml(to_docx(t)))
    @test occursin("""<w:tblPr><w:tblW w:type="pct" w:w="5000"/>""", xml(to_docx(t, DocxDefaults(width = 100 * W.percent))))
    themed_xml = SummaryTables.with_defaults(() -> xml(to_docx(t)); docx = (; width = 2 * W.inch))
    @test occursin("""<w:tblPr><w:tblW w:type="dxa" w:w="2880"/>""", themed_xml)
    themed_openxml = SummaryTables.with_defaults(() -> sprint(show, MIME"QuartoNotebookRunner/openxml"(), t); docx = (; width = W.automatic))
    @test occursin("""<w:tblPr><w:tblW w:type="auto" w:w="0"/>""", themed_openxml)
end

@testset "Defaults" begin
    # Test that with_defaults works temporarily and doesn't affect subsequent code
    original_defaults = SummaryTables.defaults()
    
    # Test round_digits default change with with_defaults
    SummaryTables.with_defaults(round_digits = 5) do
        current_defaults = SummaryTables.defaults()
        @test current_defaults.round_digits == 5
        @test current_defaults.round_mode == original_defaults.round_mode  # other fields unchanged
        @test current_defaults.trailing_zeros == original_defaults.trailing_zeros
    end
    
    # After with_defaults scope, should be back to original
    after_defaults = SummaryTables.defaults()
    @test after_defaults.round_digits == original_defaults.round_digits
    @test after_defaults == original_defaults
    
    # Test multiple parameters with with_defaults
    SummaryTables.with_defaults(round_digits = 2, round_mode = :digits, trailing_zeros = true) do
        current_defaults = SummaryTables.defaults()
        @test current_defaults.round_digits == 2
        @test current_defaults.round_mode == :digits
        @test current_defaults.trailing_zeros == true
        @test current_defaults.linebreak_footnotes == original_defaults.linebreak_footnotes  # unchanged
    end
    
    # Test that defaults! works persistently within with_defaults scope
    SummaryTables.with_defaults(round_digits = 1) do
        # Change defaults with defaults!
        SummaryTables.defaults!(round_digits = 4, round_mode = :sigdigits)
        current_defaults = SummaryTables.defaults()
        @test current_defaults.round_digits == 4
        @test current_defaults.round_mode == :sigdigits
        
        # Another call to defaults! should overwrite
        SummaryTables.defaults!(round_digits = 6)
        current_defaults = SummaryTables.defaults()
        @test current_defaults.round_digits == 6
        @test current_defaults.round_mode == original_defaults.round_mode
    end
    
    # After with_defaults scope ends, should be back to original
    final_defaults = SummaryTables.defaults()
    @test final_defaults == original_defaults
    
    @test_throws MethodError SummaryTables.defaults!(a = "a", b = "b")
end

@testset "header and footer validation" begin
    cells = [Cell("a") Cell("b"); Cell(1) Cell(2); Cell(3) Cell(4)]
    @test_throws "Got 0" Table(cells; header = 0)
    @test_throws "Got -1" Table(cells; header = -1)
    @test_throws "Got 4" Table(cells; header = 4)
    @test_throws "Got 0" Table(cells; footer = 0)
    @test_throws "Got 4" Table(cells; footer = 4)
    @test_throws "header = 2 and footer = 2" Table(cells; header = 2, footer = 2)
    @test_throws "header = 2 and footer = 1" Table(cells; header = 2, footer = 1)
    @test Table(cells; header = 1, footer = 3) isa Table
    @test Table(cells; header = 3) isa Table
end

struct TextShowable
    v::Float64
end
Base.show(io::IO, ::MIME"text/plain", x::TextShowable) = print(io, "plain:", x.v)
Base.show(io::IO, x::TextShowable) = print(io, "fallback(", x.v, ")")

@testset "text renderer" begin
    as_string(t) = sprint(show, MIME"text/plain"(), t)

    t = Table([
        Cell("Span", merge = true, border_bottom = true) Cell("Span", merge = true, border_bottom = true) Cell("C")
        Cell(Multiline("a", "b", "c"), merge = true, valign = :center) Cell(1.23456) Cell(Annotated("x", "note"), halign = :right)
        Cell(Multiline("a", "b", "c"), merge = true, valign = :center) Cell(2) Cell(Superscript("2"))
        Cell("foot", halign = :left, indent = 12pt) Cell(nothing) Cell(missing)
    ]; header = 1, footer = 4, rowgaps = [1 => 6, 2 => 6, 3 => 6], colgaps = [1 => 12], footnotes = ["A footnote"], footnote_halign = :right)
    @test as_string(t) == """
        ━━━━━━━━━━━━━━━━━━━━━━━
             Span          C   
        ───────────────────────
          a       1.23       x¹
          b                    
          c        2       ²   
        ───────────────────────
          foot          missing
        ━━━━━━━━━━━━━━━━━━━━━━━
                         ¹ note
                     A footnote
        """

    t = Table([
        Cell("A wide spanning header", merge = true, border_bottom = true) Cell("A wide spanning header", merge = true, border_bottom = true) Cell("C", border_bottom = true)
        Cell("a", valign = :bottom) Cell("b", valign = :center) Cell(Multiline("c", "d", "e"), halign = :left)
    ]; footnotes = ["one", "two"], linebreak_footnotes = false)
    @test as_string(t) == """
        ━━━━━━━━━━━━━━━━━━━━━━━━━
        A wide spanning header  C
        ──────────────────────  ─
                                c
                        b       d
            a                   e
        ━━━━━━━━━━━━━━━━━━━━━━━━━
        one  two
        """

    narrow = IOContext(IOBuffer(), :limit => true, :displaysize => (24, 12))
    show(narrow, MIME"text/plain"(), t)
    @test String(take!(narrow.io)) == """
        ━━━━━━━━━━━…
        A wide span…
        ───────────…
                   …
                   …
            a      …
        ━━━━━━━━━━━…
        one  two
        """

    t = Table([Cell("a") Cell("b"); Cell(nothing) Cell(nothing); Cell("c") Cell("d")])
    @test as_string(t) == """
        ━━━━
        a  b
            
        c  d
        ━━━━
        """

    t = Table([Cell("aaaaaaaa") Cell("b")]; footnotes = [Multiline("line one", "line two")], footnote_halign = :right)
    @test as_string(t) == """
        ━━━━━━━━━━━
        aaaaaaaa  b
        ━━━━━━━━━━━
           line one
           line two
        """

    t = Table([Cell("aaaaaaaa") Cell("b")]; footnotes = ["A footnote that is longer than the table is wide, longer even than forty characters, with an overlongwordattheend"])
    @test as_string(t) == """
        ━━━━━━━━━━━
        aaaaaaaa  b
        ━━━━━━━━━━━
        A footnote that is longer than the table
        is wide, longer even than forty
        characters, with an overlongwordattheend
        """

    @test as_string(Table([Cell("a") Cell("b")]; column_padding = 2em)) == "━━━━━━\na    b\n━━━━━━\n"
    @test as_string(Table([Cell("a") Cell("b")]; colgaps = [1 => 12, 1 => 12])) == "━━━━━━\na    b\n━━━━━━\n"

    @test_throws "Invalid halign :justified" as_string(Table([Cell("a", halign = :justified);;]))
    @test_throws "Invalid valign :middle" as_string(Table([Cell("a", valign = :middle);;]))

    @test as_string(Table([Cell(TextShowable(1.5));;])) == "━━━━━━━━━\nplain:1.5\n━━━━━━━━━\n"
end
