import { Elm } from "./src/Main.elm"

const worker = new Worker("worker.js")

const app = Elm.Main.init({ node: document.getElementById("elm") })

app.ports.search.subscribe((query) =>
  worker.postMessage({
    type: "search",
    value: query,
  })
)

app.ports.getResults.subscribe((bookIds) =>
  worker.postMessage({
    type: "result",
    value: bookIds,
  })
)

worker.onmessage = function ({ data }) {
  switch (data.type) {
    case "search":
      app.ports.searchResult.send(data.value)
      break
    case "result":
      app.ports.returnResult.send(data.value)
      break
    case "loaded":
      app.ports.isLoaded.send(true)
      break
    default:
      throw new Error(`Unknown message ${JSON.stringify(data)}`)
  }
}
