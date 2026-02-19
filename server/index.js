require("dotenv").config()
const  express =require("express")
const app=express()
const port=process.env.PORT||5000;
const mongoose =require("mongoose")
const cors=require("cors")
//database connected-------->
mongoose.connect ("mongodb+srv://orbital:orbital1058@cluster0.ediaafr.mongodb.net/Consultone").then(()=>{
    console.log("database connect ho gya")
})
app.listen(port,()=>{
    console.log("server started");
})
// routes --------------->
app.get("/",(req,res)=>{
    console.log("server running ");
    res.send("port");
})