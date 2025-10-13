importScripts("elm-worker.js")

const app = Elm.Worker.init()

onmessage = ({ data }) => {
  switch (data.type) {
    case "search":
      app.ports.search.send(data.value)
      break
    case "result":
      app.ports.getResult.send(data.value)
      break
    default:
      throw new Error(`Unknown data ${JSON.stringify(data)}`)
  }
}

app.ports.searchResult.subscribe((data) =>
  postMessage({
    type: "search",
    value: data,
  })
)

app.ports.returnResult.subscribe((data) =>
  postMessage({
    type: "result",
    value: data,
  })
)

app.ports.returnLoaded.subscribe((data) =>
  postMessage({
    type: "loaded",
    value: data,
  })
)
