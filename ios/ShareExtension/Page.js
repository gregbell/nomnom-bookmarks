// Safari runs this inside the page that is being shared, so the sheet has a title
// and a description without using the network. What a page says about itself is
// untrusted text: it is shown and saved, never acted on.
var ExtensionPreprocessingJS = {
  run: function (arguments) {
    var say = function (selector) {
      var found = document.querySelector(selector);
      return (found && found.content) || "";
    };
    arguments.completionFunction({
      url: document.URL,
      title: say('meta[property="og:title"]') || document.title,
      description:
        say('meta[property="og:description"]') || say('meta[name="description"]'),
    });
  },
};
