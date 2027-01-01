defmodule BrainCase.Factory.Activity.GitHubTest do
  use ExUnit.Case, async: true

  alias BrainCase.Factory.Activity.GitHub.Account
  alias BrainCase.Factory.Activity.GitHub.Comment
  alias BrainCase.Factory.Activity.GitHub.Issue
  alias BrainCase.Factory.Activity.GitHub.IssueEvent
  alias BrainCase.Factory.Activity.GitHub.PullRequest
  alias BrainCase.Factory.Activity.GitHub.Review
  alias BrainCase.Factory.Activity.GitHub.ReviewComment

  @user %{"login" => "someone", "type" => "User"}

  defp json(value), do: JSON.encode!(value)

  describe "Issue" do
    test "Issue と PR を読み、タイトルと本文は読まない" do
      issues = [
        %{
          "number" => 12,
          "title" => "題",
          "body" => "本文",
          "user" => @user,
          "labels" => [%{"name" => "worker:factory"}],
          "created_at" => "2027-01-01T00:00:00Z"
        },
        %{
          "number" => 34,
          "user" => nil,
          "pull_request" => %{"url" => "x"},
          "created_at" => "2027-01-01T00:00:00.5Z"
        }
      ]

      assert Issue.parse_list(json(issues)) ==
               {:ok,
                [
                  %Issue{
                    number: 12,
                    pull_request?: false,
                    author: %Account{login: "someone", type: "User"},
                    labels: ["worker:factory"],
                    created_at: ~U[2027-01-01 00:00:00Z]
                  },
                  %Issue{
                    number: 34,
                    pull_request?: true,
                    author: nil,
                    labels: [],
                    created_at: ~U[2027-01-01 00:00:00Z]
                  }
                ]}
    end

    test "形が違えば、どこが違うかを返す" do
      assert {:error, message} = Issue.parse_list(json([%{"number" => 0}]))
      assert message =~ "issues[0].number"

      assert {:error, message} =
               Issue.parse_list(
                 json([%{"number" => 1, "user" => "x", "created_at" => "2027-01-01T00:00:00Z"}])
               )

      assert message =~ "issues[0].user"

      assert {:error, message} =
               Issue.parse_list(
                 json([
                   %{
                     "number" => 1,
                     "user" => %{"type" => "User"},
                     "created_at" => "2027-01-01T00:00:00Z"
                   }
                 ])
               )

      assert message =~ "issues[0].user.login"
      assert {:error, _message} = Issue.parse_list("{}")
    end
  end

  describe "PullRequest" do
    test "本文の Issue: #<番号> の行の番号だけを読む" do
      pull_requests = [
        %{
          "number" => 34,
          "head" => %{"ref" => "docs/12-x"},
          "body" => "## 概要\n\nIssue: #12\n\nIssue: #13\n",
          "updated_at" => "2027-01-01T00:00:00Z"
        },
        %{
          "number" => 35,
          "head" => %{"ref" => "x"},
          "body" => "Issue: #12 と関係\nIssue: #0",
          "updated_at" => "2027-01-01T00:00:00Z"
        },
        %{
          "number" => 36,
          "head" => %{"ref" => "x"},
          "body" => nil,
          "updated_at" => "2027-01-01T00:00:00Z"
        }
      ]

      assert {:ok, [first, second, third]} = PullRequest.parse_list(json(pull_requests))
      assert first.issue_line == 12
      assert first.head_ref == "docs/12-x"
      assert second.issue_line == nil
      assert third.issue_line == nil
    end

    test "形が違えば、どこが違うかを返す" do
      assert {:error, message} =
               PullRequest.parse_list(
                 json([%{"number" => 1, "updated_at" => "2027-01-01T00:00:00Z"}])
               )

      assert message =~ "pull_requests[0].head"
    end
  end

  describe "IssueEvent" do
    test "出来事を読み、ラベルの出来事だけラベルの名前を読む" do
      events = [
        %{
          "id" => 1,
          "event" => "labeled",
          "actor" => @user,
          "label" => %{"name" => "factory:ready"},
          "issue" => %{"number" => 12},
          "created_at" => "2027-01-01T00:00:00Z"
        },
        %{
          "id" => 2,
          "event" => "closed",
          "actor" => nil,
          "issue" => %{"number" => 34, "pull_request" => %{}},
          "created_at" => "2027-01-01T00:00:00Z"
        }
      ]

      assert {:ok, [labeled, closed]} = IssueEvent.parse_list(json(events))
      assert labeled.label == "factory:ready"
      assert labeled.pull_request? == false
      assert closed.label == nil
      assert closed.account == nil
      assert closed.pull_request? == true
    end

    test "ラベルの出来事にラベルがなければ、エラーにする" do
      event = %{
        "id" => 1,
        "event" => "unlabeled",
        "actor" => @user,
        "issue" => %{"number" => 12},
        "created_at" => "2027-01-01T00:00:00Z"
      }

      assert {:error, message} = IssueEvent.parse_list(json([event]))
      assert message =~ "issue_events[0].label"
    end
  end

  describe "Comment" do
    test "番号を issue_url から読み、本文が工場のレビューの印で始まるかだけを見る" do
      comment = fn id, body ->
        %{
          "id" => id,
          "user" => @user,
          "issue_url" => "https://api.github.com/repos/o/r/issues/34",
          "body" => body,
          "created_at" => "2027-01-01T00:00:00Z"
        }
      end

      comments = [
        comment.(1, Comment.factory_review_marker() <> "\n## レビュー"),
        comment.(2, "前の行\n" <> Comment.factory_review_marker()),
        comment.(3, nil),
        # 印の後に同じ行で文が続いても、改行が CRLF でも、印で始まれば工場のレビューの印とみなす
        # (factory-review.yml がレビューを数えるときと同じ)
        comment.(4, Comment.factory_review_marker() <> " 続きの文"),
        comment.(5, Comment.factory_review_marker() <> "\r\n## レビュー")
      ]

      assert {:ok, [marked, not_marked, empty, same_line, crlf]} =
               Comment.parse_list(json(comments))

      assert marked.factory_review_marker? == true
      assert same_line.factory_review_marker? == true
      assert crlf.factory_review_marker? == true
      assert marked.number == 34
      assert not_marked.factory_review_marker? == false
      assert empty.factory_review_marker? == false
    end

    test "issue_url の終わりに番号がなければ、エラーにする" do
      comment = %{
        "id" => 1,
        "user" => @user,
        "issue_url" => "https://api.github.com/repos/o/r/issues/x",
        "created_at" => "2027-01-01T00:00:00Z"
      }

      assert {:error, message} = Comment.parse_list(json([comment]))
      assert message =~ "comments[0].issue_url の終わりに番号がない"

      assert {:error, message} = Comment.parse_list(json([Map.delete(comment, "issue_url")]))
      assert message =~ "comments[0].issue_url が文字列ではない"
    end
  end

  describe "Review と ReviewComment" do
    test "番号を pull_request_url から読み、下書きは出した時刻を nil にする" do
      reviews = [
        %{
          "id" => 1,
          "user" => @user,
          "state" => "PENDING",
          "pull_request_url" => "https://api.github.com/repos/o/r/pulls/34"
        }
      ]

      assert {:ok, [%Review{number: 34, state: "PENDING", submitted_at: nil}]} =
               Review.parse_list(json(reviews))

      comments = [
        %{
          "id" => 2,
          "user" => @user,
          "pull_request_url" => "https://api.github.com/repos/o/r/pulls/34",
          "created_at" => "2027-01-01T00:00:00Z"
        }
      ]

      assert {:ok, [%ReviewComment{id: 2, number: 34}]} = ReviewComment.parse_list(json(comments))

      assert {:error, message} =
               ReviewComment.parse_list(json([Map.put(hd(comments), "pull_request_url", "x")]))

      assert message =~ "review_comments[0].pull_request_url"
    end
  end
end
