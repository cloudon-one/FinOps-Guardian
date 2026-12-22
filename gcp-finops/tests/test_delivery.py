from unittest.mock import Mock, patch

import pytest
import requests

from localpackage.recommender.recommender import Recommender


@pytest.fixture
def rec():
    with patch("google.cloud.asset_v1.AssetServiceClient"), patch("google.cloud.recommender_v1.RecommenderClient"):
        return Recommender("test", "asset")


def test_transient_retry_and_cache(rec, setup_env, mock_recommendation):
    with patch("requests.post", side_effect=[Mock(status_code=503, headers={}),
                                             Mock(status_code=200, text="ok")]) as post, patch("time.sleep"):
        rec._process_recommendations("sample", [mock_recommendation])
        assert rec._get_slack_webhook_url()
        setup_env.return_value.access_secret_version.assert_called_once()
        assert post.call_count == 2
        assert post.call_args.kwargs["timeout"] == (3, 5)
        assert not post.call_args.kwargs["allow_redirects"]


def test_timeout_redacted(rec):
    with patch("requests.post", side_effect=requests.Timeout("sensitive")) as post:
        with pytest.raises(RuntimeError) as error:
            rec._post_slack_message({})
        assert "sensitive" not in str(error.value)
        post.assert_called_once()


@pytest.mark.parametrize("status, attempts", [(302, 1), (403, 1), (503, 3)])
def test_retry_limit(rec, status, attempts):
    with patch("requests.post", return_value=Mock(status_code=status, headers={})) as post, patch("time.sleep"):
        with pytest.raises(RuntimeError):
            rec._post_slack_message({})
        assert post.call_count == attempts


def test_no_fallback(rec, setup_env, monkeypatch):
    monkeypatch.setenv("SLACK_HOOK_URL", "https://hooks.slack.com/services/old")
    setup_env.return_value.access_secret_version.return_value.payload.data = b"https://example.org"
    with pytest.raises(ValueError):
        rec._get_slack_webhook_url()


def test_single_scan_per_location(rec, mock_asset, mock_recommendation):
    rec._search_assets = Mock(return_value=[mock_asset, mock_asset])
    rec._list_recommendations = Mock(return_value=[mock_recommendation])
    rec._post_slack_message = Mock()
    rec.detect()
    rec._post_slack_message.assert_called_once()
