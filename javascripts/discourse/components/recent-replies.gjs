import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { concat } from "@ember/helper";
import { htmlSafe } from "@ember/template";
import avatar from "discourse/helpers/avatar";
import formatDate from "discourse/helpers/format-date";
import replaceEmoji from "discourse/helpers/replace-emoji";
import { ajax } from "discourse/lib/ajax";
import { i18n } from "discourse-i18n";

// The sidebar is re-created on every route transition, and each instance used
// to fire its own /posts.json request. Share one in-flight/recent request
// between instances instead.
const CACHE_TTL_MS = 60 * 1000;
let latestPosts = null;

function fetchLatestPosts() {
  const now = Date.now();
  if (latestPosts && now - latestPosts.at < CACHE_TTL_MS) {
    return latestPosts.promise;
  }

  const promise = ajax(`/posts.json`);
  latestPosts = { promise, at: now };
  // Do not cache failures
  promise.catch(() => {
    if (latestPosts?.promise === promise) {
      latestPosts = null;
    }
  });
  return promise;
}

function stripHtml(html) {
  let doc = new DOMParser().parseFromString(html, "text/html");
  return doc.body.textContent || "";
}

export default class RecentReplies extends Component {
  @tracked replies = null;

  constructor() {
    super(...arguments);
    const excerptLimit = this.args.excerptLimit || 150;
    const count = this.args.count || 5;

    fetchLatestPosts().then((data) => {
      if (this.isDestroying || this.isDestroyed) {
        return;
      }

      // TODO: would be good to add these params to the endpoint in core
      // post_type and exclude_ops

      // limit to regular posts, excluding OPs. Copy each post so the cached
      // response is never mutated.
      const results = data.latest_posts
        .filter((post) => post.post_type === 1 && post.post_number !== 1)
        .slice(0, count)
        .map((post) => {
          let excerpt = stripHtml(post.cooked);
          if (excerpt.length > excerptLimit) {
            excerpt = excerpt.substring(0, excerptLimit).trim() + "...";
          }
          return { ...post, excerpt };
        });

      this.replies = results;
    });
  }

  willDestroy() {
    super.willDestroy(...arguments);
    this.replies = null;
  }

  <template>
    <h3 class="recent-replies--heading">
      {{i18n (themePrefix "recent_replies.heading")}}
    </h3>

    <div class="recent-replies--container">
      {{#each this.replies as |reply|}}
        <div class="recent-replies--reply">
          <div class="recent-replies--col">
            {{avatar reply imageSize="small"}}
          </div>
          <div class="recent-replies--col">
            <div class="recent-replies--excerpt">
              {{reply.excerpt}}
            </div>
            <div class="recent-replies--topic-title">
              <a
                class="recent-replies--topic-link"
                href={{concat
                  "/t/"
                  reply.topic_slug
                  "/"
                  reply.topic_id
                  "/"
                  reply.post_number
                }}
              >
                {{htmlSafe (replaceEmoji reply.topic_title)}}
              </a>
            </div>
          </div>
          <div class="recent-replies--col">
            <span class="recent-replies--date">
              {{formatDate reply.created_at format="tiny"}}
            </span>
          </div>
        </div>
      {{/each}}
    </div>
  </template>
}
